// A short CRT glitch over every screen when you switch to a theme that has
// `crt = true` (Loji). It runs for under half a second, ignores the mouse and
// keyboard, and draws only shapes, so nothing is captured or saved.
// Test it any time with: qs -c rice ipc call rice glitch
import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: glitch

    property bool running: false
    property string lastTheme: ""
    readonly property int duration: 420   // ms

    function play() {
        running = true
        stopTimer.restart()
    }

    // Fire on a theme change, but not when the shell first starts
    // (lastTheme is empty then) and not for themes without CRT.
    Connections {
        target: Theme
        function onThemeIdChanged() {
            // Wait a tick: the rest of the theme (crt included) may load
            // just after the id does.
            Qt.callLater(() => {
                if (glitch.lastTheme !== "" && Theme.themeId !== glitch.lastTheme && Theme.crt)
                    glitch.play()
                glitch.lastTheme = Theme.themeId
            })
        }
    }

    Timer { id: stopTimer; interval: glitch.duration; onTriggered: glitch.running = false }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData
            visible: glitch.running
            color: "transparent"
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "rice-glitch"
            mask: Region {}   // clicks go straight through

            Canvas {
                id: canvas
                anchors.fill: parent
                property int frame: 0

                // About 25 fps; each frame is redrawn with new random bands.
                Timer {
                    interval: 40
                    repeat: true
                    running: glitch.running
                    triggeredOnStart: true
                    onTriggered: { canvas.frame++; canvas.requestPaint() }
                }

                onPaint: {
                    const ctx = getContext("2d")
                    const w = width, h = height
                    ctx.clearRect(0, 0, w, h)
                    if (!glitch.running) return

                    // Strongest at the start, fading out.
                    const t = Math.min(1, frame * 40 / glitch.duration)
                    const power = 1 - t

                    // A quick dark flash on the first frames, like a CRT blanking.
                    if (frame <= 2) {
                        ctx.fillStyle = Qt.alpha(Theme.bg, 0.55)
                        ctx.fillRect(0, 0, w, h)
                    }

                    // Torn horizontal bands, shifted sideways.
                    const bands = Math.round(4 + 10 * power)
                    for (let i = 0; i < bands; i++) {
                        const y = Math.random() * h
                        const bh = 2 + Math.random() * 40 * power
                        const shift = (Math.random() - 0.5) * 160 * power
                        ctx.fillStyle = Qt.alpha(Math.random() < 0.8 ? Theme.accent : Theme.info,
                                                 0.15 + 0.45 * power * Math.random())
                        ctx.fillRect(shift, y, w, bh)
                        // Chromatic fringe: a thin line in the second colour just below.
                        ctx.fillStyle = Qt.alpha(Theme.info, 0.35 * power)
                        ctx.fillRect(shift + 6, y + bh, w, 1)
                    }

                    // Scanlines over everything.
                    ctx.fillStyle = Qt.alpha("#000000", 0.25 * power + 0.08)
                    for (let y = frame % 3; y < h; y += 3)
                        ctx.fillRect(0, y, w, 1)

                    // One bright rolling line, like the CRT refresh.
                    const roll = (t * 1.4 % 1) * h
                    ctx.fillStyle = Qt.alpha(Theme.accent, 0.5 * power)
                    ctx.fillRect(0, roll, w, 3)
                }
            }
        }
    }
}
