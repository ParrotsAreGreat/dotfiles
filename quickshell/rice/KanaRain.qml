// Falling Japanese characters (themes with `kana_rain = true` in theme.toml).
// Each step fades the picture a little and draws one new character per column,
// so it costs very little. It stops completely while it's hidden.
import QtQuick

Canvas {
    id: rain

    property color headColor: "#ffffff"
    property color trailColor: "#b0b0b0"
    property string fontFamily: "monospace"
    property int cell: 16           // size of one character's square, in pixels
    property int stepMs: 110        // time between steps: higher = slower and cheaper

    readonly property string glyphs: "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲン波海月夜風"
    property var drops: []          // per column: { y: row, wait: steps left before it starts, last: character }

    function glyph() { return glyphs[Math.floor(Math.random() * glyphs.length)] }

    function reset() {
        const rows = Math.ceil(height / cell)
        const list = []
        for (let i = 0; i < Math.floor(width / cell); i++)
            list.push({ y: 0, wait: Math.floor(Math.random() * rows * 2), last: "" })
        drops = list
    }

    onWidthChanged: reset()
    onHeightChanged: reset()

    Timer {
        interval: rain.stepMs
        repeat: true
        running: rain.visible && rain.height >= rain.cell * 3
        onTriggered: rain.requestPaint()
    }

    onPaint: {
        const ctx = getContext("2d")
        const rows = Math.ceil(height / cell)
        const left = (width - drops.length * cell) / 2 + cell / 2

        // Fade what's there towards transparent, so the panel shows through.
        ctx.globalCompositeOperation = "destination-out"
        ctx.fillStyle = "rgba(0, 0, 0, 0.13)"
        ctx.fillRect(0, 0, width, height)
        ctx.globalCompositeOperation = "source-over"

        ctx.font = (cell - 2) + "px '" + fontFamily + "'"
        ctx.textAlign = "center"
        ctx.textBaseline = "middle"
        for (let i = 0; i < drops.length; i++) {
            const d = drops[i]
            if (d.wait > 0) { d.wait--; continue }
            const x = left + i * cell
            // The character that was the bright head turns into trail.
            if (d.y > 0) {
                ctx.clearRect(x - cell / 2, (d.y - 1) * cell, cell, cell)
                ctx.fillStyle = trailColor
                ctx.fillText(d.last, x, (d.y - 0.5) * cell)
            }
            if (d.y < rows) {
                d.last = glyph()
                ctx.fillStyle = headColor
                ctx.fillText(d.last, x, (d.y + 0.5) * cell)
                d.y++
            } else {
                d.y = 0
                d.wait = 5 + Math.floor(Math.random() * rows)
            }
        }
    }
}
