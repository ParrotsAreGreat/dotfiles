// Rice selectors. Run once at login with `qs -c rice`; the keybinds then call
//   qs -c rice ipc call rice themes       (Super+Shift+T)
//   qs -c rice ipc call rice wallpapers   (Super+Shift+W)
// All real work is done by the `rice` CLI. This file only shows choices
// and calls `rice apply <id>` or `rice wallpaper <file>`.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

ShellRoot {
    id: root

    // Hyprland may start us without ~/.cargo/bin on PATH, so use the full path.
    readonly property string rice: Quickshell.env("HOME") + "/.cargo/bin/rice"

    property string mode: ""          // "", "themes" or "wallpapers"
    property var themes: []           // from `rice list --json`
    property var wallpapers: []       // from `rice wallpaper --json`
    // Colours for the popup chrome come from the active theme (Theme.qml).

    // The monitor that has focus right now, so the popup opens where you're looking.
    function focusedScreen() {
        const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        const all = Quickshell.screens
        for (let i = 0; i < all.length; i++)
            if (all[i].name === name) return all[i]
        return all[0]
    }

    function open(what) {
        if (mode === what) { close(); return }   // same key again closes it
        mode = ""
        pending = what
        listThemes.running = true
    }
    function close() { mode = "" }

    property string pending: ""

    Process {
        id: listThemes
        command: [root.rice, "list", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.themes = JSON.parse(text) } catch (e) { root.themes = [] }
                if (root.pending === "wallpapers") listWallpapers.running = true
                else root.show()
            }
        }
    }

    Process {
        id: listWallpapers
        command: [root.rice, "wallpaper", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.wallpapers = JSON.parse(text).wallpapers } catch (e) { root.wallpapers = [] }
                root.show()
            }
        }
    }

    function show() {
        popup.screen = focusedScreen()
        mode = pending
        pending = ""
    }

    function applyTheme(id) {
        close()
        Quickshell.execDetached([rice, "apply", id])
    }
    function applyWallpaper(name) {
        close()
        Quickshell.execDetached([rice, "wallpaper", name])
    }

    SystemMonitor { id: monitor }
    Glitch { id: glitchFx }
    MusicPopup { id: musicPopup }
    LockScreen { id: lockScreen }

    IpcHandler {
        target: "rice"
        function themes(): void { root.open("themes") }
        function wallpapers(): void { root.open("wallpapers") }
        function close(): void { root.close() }
        // Super+I: the system monitor on the side screen.
        function sysmon(): void { monitor.toggle() }
        // Super+P: the music pop-down.
        function music(): void { musicPopup.toggle() }
        // Super+L: lock the screen.
        function lock(): void { lockScreen.lock() }
        // `rice apply` calls this so open panels recolour right away.
        function reloadTheme(): void { Theme.reload() }
        // Plays the switch glitch by hand, for testing.
        function glitch(): void { glitchFx.play() }
    }

    PanelWindow {
        id: popup
        visible: root.mode !== ""
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace: "rice-selector"

        // Dim the desktop; clicking outside the selector closes it.
        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Theme.bg, 0.6)
            MouseArea { anchors.fill: parent; onClicked: root.close() }
        }

        Loader {
            anchors.fill: parent
            focus: true
            active: root.mode !== ""
            sourceComponent: root.mode === "themes" ? themeStrip : wallpaperCarousel
            onLoaded: item.forceActiveFocus()
        }

        Component {
            id: themeStrip
            ThemeStrip {
                themes: root.themes
                onPicked: id => root.applyTheme(id)
                onCancelled: root.close()
            }
        }
        Component {
            id: wallpaperCarousel
            WallpaperCarousel {
                wallpapers: root.wallpapers
                accent: Theme.accent
                textColor: Theme.text
                onPicked: name => root.applyWallpaper(name)
                onCancelled: root.close()
            }
        }
    }
}
