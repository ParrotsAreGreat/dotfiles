// Music pop-down: Super+P drops it from the top of the screen you're on.
// Shows the current player (Spotify first) through MPRIS: cover, title,
// artist, a seek bar, controls with shuffle/repeat, and a cava visualizer in the theme's colours.
// A vertical volume bar on the right sets the player's own volume (drag it,
// or scroll anywhere); system volume isn't touched.
// Esc or Super+P again closes it. cava only runs while it's open.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris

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

    // ---- volume of the PLAYER only (Spotify's own slider, through MPRIS),
    // so system volume and other apps stay as they are.
    readonly property bool hasVolume: player !== null && player.volumeSupported
    readonly property real volume: player?.volume ?? 0
    property real unmutedVolume: 0.5
    readonly property bool muted: hasVolume && volume === 0

    function setVolume(v) {
        if (hasVolume) player.volume = Math.max(0, Math.min(1, v))
    }
    function toggleMute() {
        if (!hasVolume) return
        if (muted) setVolume(unmutedVolume > 0 ? unmutedVolume : 0.5)
        else { unmutedVolume = volume; setVolume(0) }
    }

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
        implicitWidth: 600
        implicitHeight: 300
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
                onWheel: e => music.setVolume(music.volume + (e.angleDelta.y > 0 ? 0.05 : -0.05))
            }

            // ---- top: cover | text + seek | volume
            RowLayout {
                id: top
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                height: 150
                spacing: 18

                Rectangle {
                    Layout.preferredWidth: 150
                    Layout.preferredHeight: 150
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
                    Layout.fillHeight: true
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
                    Item { Layout.fillHeight: true }

                    // Seek bar: click or drag to jump.
                    Item {
                        Layout.fillWidth: true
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
                }

                // Vertical volume (player only): drag/click the bar, click the number to mute.
                ColumnLayout {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 36
                    spacing: 6
                    visible: music.hasVolume

                    Item {
                        Layout.fillHeight: true
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 14
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 4; height: parent.height; radius: 2
                            color: Theme.raised
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width; radius: 2
                                height: parent.height * Math.min(1, music.volume)
                                color: music.muted ? Theme.accent2 : Theme.accent
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            function set(y) { music.setVolume(1 - (y - 6) / (height - 12)) }
                            onPressed: e => set(e.y)
                            onPositionChanged: e => { if (pressed) set(e.y) }
                        }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: music.muted ? "MUTE" : Math.round(music.volume * 100) + "%"
                        color: music.muted ? Theme.accent2 : Theme.text
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            cursorShape: Qt.PointingHandCursor
                            onClicked: music.toggleMute()
                        }
                    }
                }
            }

            // ---- controls, centred on the whole card
            Row {
                id: controls
                anchors.top: top.bottom
                anchors.topMargin: 8
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 44
                // Shuffle: lit when on.
                ModeButton {
                    glyph: "⇄"
                    lit: music.player?.shuffle ?? false
                    usable: music.player?.shuffleSupported ?? false
                    onClicked: music.player.shuffle = !music.player.shuffle
                }
                Repeater {
                    // Plain Unicode shapes in the mono font, so no colour emoji.
                    model: [
                        { glyph: "|◀", act: () => music.player.previous(), on: () => music.player?.canGoPrevious },
                        { glyph: music.player?.isPlaying ? "❚❚" : "▶", act: () => music.player.togglePlaying(), on: () => music.player?.canTogglePlaying },
                        { glyph: "▶|", act: () => music.player.next(), on: () => music.player?.canGoNext }
                    ]
                    Text {
                        required property var modelData
                        width: 48
                        height: 40
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: modelData.glyph
                        color: area.containsMouse ? Theme.highlight : Theme.accent
                        opacity: modelData.on() ? 1 : 0.35
                        font.family: Theme.fontMono
                        font.pixelSize: 34
                        font.bold: true
                        MouseArea {
                            id: area
                            anchors.fill: parent
                            anchors.margins: -8
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (parent.modelData.on()) parent.modelData.act()
                        }
                    }
                }
                // Repeat: off -> whole playlist -> this song (shows a small 1).
                ModeButton {
                    glyph: music.player?.loopState === MprisLoopState.Track ? "↻¹" : "↻"
                    lit: (music.player?.loopState ?? MprisLoopState.None) !== MprisLoopState.None
                    usable: music.player?.loopSupported ?? false
                    onClicked: {
                        const l = music.player.loopState
                        music.player.loopState = l === MprisLoopState.None ? MprisLoopState.Playlist
                                               : l === MprisLoopState.Playlist ? MprisLoopState.Track
                                               : MprisLoopState.None
                    }
                }
            }

            // ---- visualizer in its own strip at the bottom
            Row {
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottomMargin: 8
                spacing: 3
                Repeater {
                    model: music.bars.length
                    Rectangle {
                        required property int index
                        readonly property real v: (music.bars[index] ?? 0) / 100
                        width: (card.width - 24) / Math.max(music.bars.length, 1) - 3
                        height: Math.max(2, v * 40)
                        anchors.bottom: parent.bottom
                        radius: 1
                        color: Theme.accent
                        opacity: 0.4 + 0.6 * v   // louder = brighter, same colour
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

    // Small toggle for shuffle/repeat, same mono font as the big controls.
    component ModeButton: Text {
        property string glyph
        property bool lit
        property bool usable
        signal clicked()
        width: 40
        height: 40
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: glyph
        color: lit || modeArea.containsMouse ? Theme.highlight : Theme.accent
        opacity: !usable ? 0.2 : lit ? 1 : 0.45
        font.family: Theme.fontMono
        font.pixelSize: 24
        font.bold: true
        MouseArea {
            id: modeArea
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (parent.usable) parent.clicked()
        }
    }
}
