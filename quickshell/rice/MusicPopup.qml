// Music pop-down: Super+P drops it from the top of the screen you're on.
// Shows the current player (Spotify first) through MPRIS: cover, title,
// artist, a seek bar, controls, and a cava visualizer in the theme's colours.
// Esc or Super+P again closes it. cava only runs while it's open.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire

Scope {
    id: music

    property bool open: false
    property var bars: []

    function toggle() { open = !open }

    // Spotify if it's there, else whatever is playing, else the first player.
    readonly property var player: {
        const all = Mpris.players.values
        let playing = null
        for (let i = 0; i < all.length; i++) {
            if ((all[i].identity ?? "").toLowerCase().includes("spotify")) return all[i]
            if (playing === null && all[i].isPlaying) playing = all[i]
        }
        return playing ?? (all.length > 0 ? all[0] : null)
    }

    function focusedScreen() {
        const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        const all = Quickshell.screens
        for (let i = 0; i < all.length; i++)
            if (all[i].name === name) return all[i]
        return all[0]
    }
    onOpenChanged: if (open) {
        win.screen = focusedScreen()
        card.forceActiveFocus()
    }

    function time(sec) {
        if (!(sec > 0)) return "0:00"
        const s = Math.floor(sec)
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }

    // ---- volume: the default output, and the list to switch between
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var sinks: {
        const out = []
        const all = Pipewire.nodes.values
        for (let i = 0; i < all.length; i++)
            if (all[i].isSink && !all[i].isStream && all[i].audio) out.push(all[i])
        return out
    }
    // PipeWire only fills in volume/mute for nodes something is tracking.
    PwObjectTracker { objects: music.sinks }

    function setVolume(v) {
        if (sink && sink.audio) { sink.audio.muted = false; sink.audio.volume = Math.max(0, Math.min(1, v)) }
    }
    function nextOutput() {
        if (sinks.length < 2) return
        const i = sinks.indexOf(sink)
        Pipewire.preferredDefaultAudioSink = sinks[(i + 1) % sinks.length]
    }
    function sinkName(n) { return n ? (n.nickname || n.description || n.name) : "no output" }

    // MPRIS doesn't push the position, so ask for it while playing.
    Timer {
        interval: 500
        repeat: true
        running: music.open && music.player !== null && music.player.isPlaying
        onTriggered: music.player.positionChanged()
    }

    // cava: one line of "n;n;n;...;" (0-100) per frame.
    Process {
        running: music.open
        command: ["cava", "-p", Quickshell.shellDir + "/cava.conf"]
        stdout: SplitParser {
            onRead: line => music.bars = line.split(";").filter(v => v !== "").map(Number)
        }
        onRunningChanged: if (!running) music.bars = []
    }

    PanelWindow {
        id: win
        visible: music.open || slide.running
        color: "transparent"
        anchors.top: true
        // Ignore other panels' reserved space so the system monitor on the
        // side screen doesn't push it off centre; the margin clears Waybar.
        margins.top: 48
        implicitWidth: 560
        implicitHeight: 310
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "rice-music"
        WlrLayershell.keyboardFocus: music.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        Rectangle {
            id: card
            width: parent.width
            height: parent.height
            y: music.open ? 0 : -height - 20
            Behavior on y { NumberAnimation { id: slide; duration: 220; easing.type: Easing.OutCubic } }

            color: Qt.alpha(Theme.bg, Math.max(Theme.opacity, 0.85))
            radius: Theme.rounding
            border.width: 2
            border.color: Theme.accent
            focus: music.open
            Keys.onEscapePressed: music.open = false

            WheelHandler {
                onWheel: e => music.setVolume((music.sink?.audio?.volume ?? 0) + (e.angleDelta.y > 0 ? 0.05 : -0.05))
            }

            // Visualizer behind everything, along the bottom.
            Row {
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottomMargin: 6
                spacing: 3
                Repeater {
                    model: music.bars.length
                    Rectangle {
                        required property int index
                        readonly property real v: (music.bars[index] ?? 0) / 100
                        width: (card.width - 24) / Math.max(music.bars.length, 1) - 3
                        height: Math.max(2, v * 48)   // own strip, never reaches the controls
                        anchors.bottom: parent.bottom
                        radius: 1
                        color: Theme.accent
                        opacity: 0.4 + 0.6 * v   // louder = brighter, same colour
                    }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 18
                anchors.bottomMargin: 18 + 56   // leave the bottom strip to the visualizer
                spacing: 18

                // Cover art
                Rectangle {
                    Layout.preferredWidth: 150
                    Layout.preferredHeight: 150
                    Layout.alignment: Qt.AlignTop
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.accent2
                    Image {
                        anchors.fill: parent
                        anchors.margins: 1
                        source: music.player?.trackArtUrl ?? ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 6

                    Text {
                        text: "[ NOW PLAYING ]"
                        color: Theme.accent
                        font.family: Theme.fontLabel
                        font.pixelSize: 14
                        font.weight: Font.Black
                        font.letterSpacing: 1
                    }
                    Text {
                        Layout.fillWidth: true
                        text: music.player ? (music.player.trackTitle || "Unknown title") : "Nothing playing"
                        color: Theme.highlight
                        font.family: Theme.fontTitle
                        font.pixelSize: 22
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: music.player !== null
                        text: (music.player?.trackArtist ?? "") + (music.player?.trackAlbum ? "  ·  " + music.player.trackAlbum : "")
                        color: Theme.text
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }

                    // Seek bar: click or drag to jump.
                    Item {
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        Layout.preferredHeight: 14
                        visible: music.player !== null && music.player.lengthSupported
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width; height: 4; radius: 2
                            color: Theme.raised
                            Rectangle {
                                width: parent.width * Math.min(1, (music.player?.position ?? 0) / Math.max(music.player?.length ?? 1, 1))
                                height: parent.height; radius: 2
                                color: Theme.accent
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: music.player?.canSeek ?? false
                            cursorShape: Qt.PointingHandCursor
                            function seek(x) { music.player.position = Math.max(0, Math.min(1, x / width)) * music.player.length }
                            onPressed: e => seek(e.x)
                            onPositionChanged: e => { if (pressed) seek(e.x) }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        visible: music.player !== null && music.player.lengthSupported
                        Text { text: music.time(music.player?.position); color: Theme.text; font.family: Theme.fontMono; font.pixelSize: 12 }
                        Item { Layout.fillWidth: true }
                        Text { text: music.time(music.player?.length); color: Theme.text; font.family: Theme.fontMono; font.pixelSize: 12 }
                    }

                    // Volume: drag/click the bar or scroll anywhere on the card.
                    // Click the speaker to mute, the device name to switch output.
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        spacing: 10
                        visible: music.sink !== null
                        Text {
                            text: (music.sink?.audio?.muted ?? false) ? "🔇" : "🔊"
                            color: Theme.accent
                            font.pixelSize: 14
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (music.sink?.audio) music.sink.audio.muted = !music.sink.audio.muted
                            }
                        }
                        Item {
                            Layout.preferredWidth: 140
                            Layout.preferredHeight: 14
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width; height: 4; radius: 2
                                color: Theme.raised
                                Rectangle {
                                    width: parent.width * Math.min(1, music.sink?.audio?.volume ?? 0)
                                    height: parent.height; radius: 2
                                    color: (music.sink?.audio?.muted ?? false) ? Theme.accent2 : Theme.accent
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onPressed: e => music.setVolume(e.x / width)
                                onPositionChanged: e => { if (pressed) music.setVolume(e.x / width) }
                            }
                        }
                        Text {
                            text: Math.round((music.sink?.audio?.volume ?? 0) * 100) + "%"
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: 12
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                            text: (music.sinks.length > 1 ? "⇄ " : "") + music.sinkName(music.sink)
                            color: switchArea.containsMouse ? Theme.highlight : Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: 12
                            elide: Text.ElideLeft
                            MouseArea {
                                id: switchArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: music.sinks.length > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: music.nextOutput()
                            }
                        }
                    }

                    // Controls
                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 28
                        Repeater {
                            model: [
                                { glyph: "⏮", act: () => music.player.previous(), on: () => music.player?.canGoPrevious },
                                { glyph: music.player?.isPlaying ? "⏸" : "▶", act: () => music.player.togglePlaying(), on: () => music.player?.canTogglePlaying },
                                { glyph: "⏭", act: () => music.player.next(), on: () => music.player?.canGoNext }
                            ]
                            Text {
                                required property var modelData
                                text: modelData.glyph
                                color: area.containsMouse ? Theme.highlight : Theme.accent
                                opacity: modelData.on() ? 1 : 0.35
                                font.pixelSize: 26
                                MouseArea {
                                    id: area
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: if (parent.modelData.on()) parent.modelData.act()
                                }
                            }
                        }
                    }
                }
            }

            // Faint CRT scanlines for themes that use them.
            Canvas {
                anchors.fill: parent
                visible: Theme.crt
                opacity: 0.08
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.fillStyle = "#000000"
                    for (let y = 0; y < height; y += 3) ctx.fillRect(0, y, width, 1)
                }
            }
        }
    }
}
