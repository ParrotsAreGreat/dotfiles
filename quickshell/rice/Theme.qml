// The active rice theme for every Quickshell widget. Use Theme.accent,
// Theme.fontMono, ... instead of hex codes, and the widget recolours by itself
// when you switch themes.
//
// Source: ~/.local/state/rice/quickshell.json, written by `rice apply`
// (template: rice/templates/quickshell.json). Until a theme has been applied
// the file is missing and the Ink & Sakura colours below are used.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: theme

    // Re-read the file now. `rice apply` calls this over IPC as a backup,
    // in case the file watcher misses the engine's write-then-rename.
    function reload() { view.reload() }

    FileView {
        id: view
        path: Quickshell.env("HOME") + "/.local/state/rice/quickshell.json"
        watchChanges: true
        onFileChanged: reload()

        JsonAdapter {
            id: json
            property string theme: ""
            property string name: ""
            property string mode: "dark"
            property var palette: ({})
            property var fonts: ({})
            property var style: ({})
        }
    }

    readonly property string themeId: json.theme
    readonly property string name: json.name
    readonly property bool light: json.mode === "light"

    // Palette roles, same names as theme.toml.
    readonly property color bg:        json.palette.bg        ?? "#1d1416"
    readonly property color surface:   json.palette.surface   ?? "#2a1d20"
    readonly property color raised:    json.palette.raised    ?? "#3b2a2e"
    readonly property color accent:    json.palette.accent    ?? "#b8474d"
    // Labels, bars and controls. Same as accent unless the theme sets palette.label.
    readonly property color label:     json.palette.label     ?? accent
    readonly property color accent2:   json.palette.accent2   ?? "#d9707a"
    readonly property color highlight: json.palette.highlight ?? "#e8a9a5"
    readonly property color text:      json.palette.text      ?? "#f0e6e0"
    readonly property color muted:     json.palette.muted     ?? "#6b5a5e"
    readonly property color info:      json.palette.info      ?? "#6a86b0"
    readonly property color warn:      json.palette.warn      ?? "#d4a45e"
    readonly property color error:     json.palette.error     ?? "#d9707a"
    readonly property color ok:        json.palette.ok        ?? "#82a8a2"

    readonly property string fontMono:  json.fonts.mono  ?? "monospace"
    readonly property string fontTitle: json.fonts.title ?? "sans-serif"
    readonly property string fontLabel: json.fonts.label ?? "monospace"
    readonly property string fontCjk:   json.fonts.cjk   ?? "sans-serif"

    // Background opacity for panels, 0.0 to 1.0, same as the theme's app_opacity.
    readonly property real opacity: json.style.opacity ?? 0.85
    readonly property int rounding: json.style.rounding ?? 12
    // Scanlines and the switch glitch (Loji).
    readonly property bool crt: json.style.crt ?? false
    // Falling kana at the bottom of the system panel (ASCII).
    readonly property bool kanaRain: json.style.kana_rain ?? false
    // Falling snow in the same place (the winter themes).
    readonly property bool snow: json.style.snow ?? false
}
