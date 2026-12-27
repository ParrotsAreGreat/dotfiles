// Falling snow (themes with `snow = true` in theme.toml). Small dots far away,
// six-armed flakes up close, which fall faster and sway a little.
// It stops completely while it's hidden.
import QtQuick

Canvas {
    id: snow

    property color nearColor: "#ffffff"
    property color farColor: "#b0c4de"
    property color sparkColor: "#ffcf7a"    // a few flakes catch this light
    property int stepMs: 60                 // time between frames: higher = cheaper, less smooth
    property real density: 2200             // square pixels per flake: lower = more snow

    property var flakes: []

    function flake(y) {
        const depth = Math.random()         // 0 = far away, 1 = close
        return {
            x: Math.random() * width, y: y,
            r: 1 + depth * 4,
            speed: 0.35 + depth * 0.9,
            sway: 3 + Math.random() * 8,
            phase: Math.random() * 6.28,
            turn: Math.random() * 6.28,
            alpha: 0.35 + depth * 0.55,
            color: Math.random() < 0.12 ? sparkColor : depth > 0.5 ? nearColor : farColor
        }
    }

    function reset() {
        const list = []
        for (let i = 0; i < width * height / density; i++) list.push(flake(Math.random() * height))
        flakes = list
    }

    onWidthChanged: reset()
    onHeightChanged: reset()

    Timer {
        interval: snow.stepMs
        repeat: true
        running: snow.visible && snow.height >= 48
        onTriggered: snow.requestPaint()
    }

    onPaint: {
        const ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        ctx.lineWidth = 1
        for (let i = 0; i < flakes.length; i++) {
            const f = flakes[i]
            f.y += f.speed
            f.phase += 0.03
            f.turn += 0.01
            if (f.y > height + f.r) flakes[i] = flake(-6)

            const x = f.x + Math.sin(f.phase) * f.sway
            // Fade in at the top and out at the bottom, so flakes don't pop.
            const edge = Math.max(0, Math.min(1, f.y / 40, (height - f.y) / 40))
            ctx.globalAlpha = f.alpha * edge
            ctx.beginPath()
            if (f.r < 3) {
                ctx.fillStyle = f.color
                ctx.arc(x, f.y, f.r * 0.6, 0, 6.29)
                ctx.fill()
            } else {
                ctx.strokeStyle = f.color
                for (let k = 0; k < 3; k++) {
                    const a = f.turn + k * Math.PI / 3
                    const dx = Math.cos(a) * f.r, dy = Math.sin(a) * f.r
                    ctx.moveTo(x - dx, f.y - dy)
                    ctx.lineTo(x + dx, f.y + dy)
                }
                ctx.stroke()
            }
        }
        ctx.globalAlpha = 1
    }
}
