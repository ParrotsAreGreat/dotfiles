// System monitor: a panel on the right edge of the side monitor (HP at home,
// MSI at dad's). Super+I toggles it; it remembers open/closed across logins.
// All numbers come from sakura-reactor (one JSON line a second), which only
// runs while the panel is open. Colours and fonts come from Theme.qml.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: mon

    property bool open: false
    property var s: ({})          // latest line from sakura-reactor

    function toggle() {
        open = !open
        state.setText(open ? "open\n" : "closed\n")
    }

    // ---- remember open/closed in ~/.local/state/rice/sysmon
    FileView {
        id: state
        path: Quickshell.env("HOME") + "/.local/state/rice/sysmon"
        onLoaded: mon.open = text().trim() === "open"
    }

    // ---- data
    Process {
        running: mon.open
        command: [Quickshell.env("HOME") + "/dotfiles/sakura-reactor/target/release/sakura-reactor"]
        stdout: SplitParser {
            onRead: line => { try { mon.s = JSON.parse(line) } catch (e) {} }
        }
    }

    // ---- which screen: the side monitor by model, else the second screen
    function sideScreen() {
        const all = Quickshell.screens
        for (let i = 0; i < all.length; i++) {
            const m = (all[i].model ?? "") + " " + (all[i].name ?? "")
            if (m.includes("Z24n") || m.includes("MAG245R")) return all[i]
        }
        return all.length > 1 ? all[1] : all[0]
    }

    // ---- fan names. The fan chip only says fan1, fan2, ...; this is the usual
    // header order on MSI B650 boards (fan2 = pump header). Rename freely.
    readonly property var fanNames: ({
        fan1: "CPU", fan2: "Pump", fan3: "Sys 1", fan4: "Sys 2",
        fan5: "Sys 3", fan6: "Sys 4", fan7: "Sys 5", fan8: "Sys 6"
    })

    // ---- formatting
    function gib(bytes) { return (bytes / 1073741824).toFixed(1) }
    function rate(bps) {
        if (bps === undefined || bps === null) return "-"
        if (bps >= 1048576) return (bps / 1048576).toFixed(1) + " MB/s"
        return (bps / 1024).toFixed(1) + " kB/s"
    }
    function temp(c) { return c === undefined || c < 0 ? "--" : "+" + c.toFixed(1) + "°C" }

    PanelWindow {
        visible: mon.open
        screen: mon.sideScreen()
        anchors { top: true; bottom: true; right: true }
        implicitWidth: 360
        exclusiveZone: implicitWidth        // tiled windows make room
        color: "transparent"
        WlrLayershell.namespace: "rice-sysmon"
        WlrLayershell.layer: WlrLayer.Top

        Rectangle {
            id: card
            anchors.fill: parent
            anchors.margins: 10
            radius: Theme.rounding
            color: Qt.alpha(Theme.bg, Math.max(Theme.opacity, 0.6))
            border.width: 1
            border.color: Theme.label

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 14

                Text {
                    text: "[ SYSTEM ]"
                    color: Theme.label
                    font.family: Theme.fontLabel
                    font.pixelSize: 18
                    font.bold: true
                }

                Meter { label: "CPU LOAD"; value: mon.s.cpu_load ?? 0; detail: Math.round(mon.s.cpu_load ?? 0) + "%" }
                Meter {
                    label: "RAM"
                    value: mon.s.ram ? mon.s.ram.percent : 0
                    detail: mon.s.ram ? mon.gib(mon.s.ram.used) + " / " + mon.gib(mon.s.ram.total) + " GiB" : "-"
                }
                Meter {
                    label: "GPU LOAD"
                    visible: !!mon.s.gpu_stats
                    value: mon.s.gpu_stats ? mon.s.gpu_stats.load : 0
                    detail: Math.round(value) + "%"
                }
                Meter {
                    label: "VRAM"
                    visible: !!mon.s.gpu_stats
                    value: mon.s.gpu_stats ? mon.s.gpu_stats.vram.percent : 0
                    detail: mon.s.gpu_stats ? mon.gib(mon.s.gpu_stats.vram.used) + " / " + mon.gib(mon.s.gpu_stats.vram.total) + " GiB" : "-"
                }
                Meter {
                    label: "DISK /"
                    value: mon.s.disk ? mon.s.disk.percent : 0
                    detail: mon.s.disk ? mon.gib(mon.s.disk.used) + " / " + mon.gib(mon.s.disk.total) + " GiB" : "-"
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Stat { label: "CPU TEMP"; value: mon.temp(mon.s.cpu) }
                    Stat { label: "GPU TEMP"; value: mon.temp(mon.s.gpu) }
                }

                // Cooling on the left, network and the busiest programs beside it.
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Section {
                        label: "COOLING"
                        lines: (mon.s.fans ?? []).map(f => "> " + (mon.fanNames[f.label] ?? f.label) + ": " + f.rpm + " RPM")
                               .concat(mon.s.gpu_stats && mon.s.gpu_stats.fan !== null
                                       ? ["> GPU fan: " + (Math.round(mon.s.gpu_stats.fan) === 0 ? "idle" : Math.round(mon.s.gpu_stats.fan) + "%")] : [])
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1            // same width as Cooling
                        Layout.alignment: Qt.AlignTop
                        spacing: 14
                        Section {
                            label: "NETWORK"
                            lines: ["↓ " + mon.rate(mon.s.net_down), "↑ " + mon.rate(mon.s.net_up)]
                        }
                        Section {
                            label: "TOP"
                            lines: (mon.s.top ?? []).map(p => "> " + p.name)
                            values: (mon.s.top ?? []).map(p => Math.round(p.cpu) + "%")
                        }
                    }
                }

                Item { Layout.fillHeight: true; visible: !Theme.kanaRain && !Theme.snow }   // push everything up

                // Falling kana in the free space (ASCII theme).
                KanaRain {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: Theme.kanaRain
                    headColor: Theme.highlight
                    trailColor: Theme.label
                    fontFamily: Theme.fontMono
                }

                // Falling snow in the free space (winter themes).
                Snow {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: Theme.snow
                    nearColor: Theme.highlight
                    farColor: Theme.label
                    sparkColor: Theme.accent2
                }

                // The theme's emblem at the bottom (Loji: the Long March coat of arms).
                // Put a PNG at rice/themes/<theme>/sysmon/emblem.png; it's gitignored
                // because it's usually fan art. No file, no emblem.
                Image {
                    id: emblem
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 270
                    Layout.preferredHeight: 270
                    Layout.bottomMargin: 8
                    visible: status === Image.Ready
                    source: "file://" + Quickshell.env("HOME") + "/dotfiles/rice/themes/" + Theme.themeId + "/sysmon/emblem.png"
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: 540                // sharp, without loading a huge file
                    smooth: true
                    mipmap: true
                    cache: false
                }
            }

            // Loji: faint CRT scanlines over the card.
            Canvas {
                anchors.fill: parent
                visible: Theme.crt
                opacity: 0.08
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.fillStyle = "#000000"
                    for (let y = 0; y < height; y += 3) ctx.fillRect(0, y, width, 1)
                }
                onHeightChanged: requestPaint()
            }
        }
    }

    // ---- building blocks
    component Meter: ColumnLayout {
        property string label
        property real value: 0          // 0..100
        property string detail
        Layout.fillWidth: true
        spacing: 4
        RowLayout {
            Layout.fillWidth: true
            Text { text: "[ " + label + " ]"; color: Theme.label; font.family: Theme.fontLabel; font.pixelSize: 15; font.weight: Font.Black; font.letterSpacing: 1 }
            Item { Layout.fillWidth: true }
            Text { text: detail; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: 13 }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 8
            radius: 2
            color: Theme.surface
            Rectangle {
                width: parent.width * Math.min(Math.max(value, 0), 100) / 100
                height: parent.height
                radius: 2
                color: value > 85 ? Theme.error : Theme.label
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
        }
    }

    component Stat: Rectangle {
        property string label
        property string value
        Layout.fillWidth: true
        implicitHeight: 64
        radius: Theme.rounding / 2
        color: "transparent"
        border.width: 1
        border.color: Theme.accent2
        Column {
            anchors.centerIn: parent
            spacing: 4
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "[ " + label + " ]"; color: Theme.label; font.family: Theme.fontLabel; font.pixelSize: 14; font.weight: Font.Black; font.letterSpacing: 1 }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: value; color: Theme.highlight; font.family: Theme.fontMono; font.pixelSize: 20; font.bold: true }
        }
    }

    component Section: ColumnLayout {
        id: section
        property string label
        property var lines: []
        property var values: []         // optional, one per line, lined up on the right
        Layout.fillWidth: true
        Layout.preferredWidth: 1        // two next to each other share the width equally
        Layout.alignment: Qt.AlignTop
        spacing: 2
        Text { text: "[ " + label + " ]"; color: Theme.label; font.family: Theme.fontLabel; font.pixelSize: 15; font.weight: Font.Black; font.letterSpacing: 1 }
        Repeater {
            model: lines
            RowLayout {
                id: row
                required property string modelData
                required property int index
                Layout.fillWidth: true
                spacing: 6
                Text { Layout.fillWidth: true; text: row.modelData; elide: Text.ElideRight; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: 13 }
                Text { visible: text !== ""; text: section.values[row.index] ?? ""; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: 13 }
            }
        }
    }
}
