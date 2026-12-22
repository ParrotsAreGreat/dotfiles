// The rice login screen. greetd runs it inside a small Hyprland as the
// `greeter` user (see greeter/hyprland.lua and greeter/install.sh).
//
// Colours and wallpaper come from /var/lib/rice-greeter, which `rice apply`
// keeps up to date, so the login screen follows the active theme.
//
// PREVIEW: run `qs -p ~/dotfiles/greeter/quickshell/shell.qml` on your desktop.
// Without greetd it reads your own theme, can't log in, and Esc closes it.
//
// Keys: type the password, Enter logs in. Up/Down changes the session.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd

ShellRoot {
    id: root

    readonly property bool preview: !Greetd.available
    readonly property string home: Quickshell.env("HOME")
    readonly property string dir: preview ? home + "/.local/state/rice" : "/var/lib/rice-greeter"
    readonly property string themeFile: dir + (preview ? "/quickshell.json" : "/theme.json")
    readonly property string wallpaper: "file://" + dir + "/wallpaper"
    readonly property string user: Quickshell.env("RICE_GREETER_USER") || Quickshell.env("USER") || "parrot"

    property string message: preview ? "preview: greetd isn't running, so login is off. Esc closes." : ""
    property bool failed: false
    property bool busy: false
    property string password: ""

    // ---- theme ------------------------------------------------------------
    FileView {
        path: root.themeFile
        JsonAdapter {
            id: theme
            property var palette: ({})
            property var fonts: ({})
            property var style: ({})
        }
    }
    readonly property color bg: theme.palette.bg ?? "#050101"
    readonly property color surface: theme.palette.surface ?? "#1a0909"
    readonly property color accent: theme.palette.label ?? theme.palette.accent ?? "#d42a2a"
    readonly property color accent2: theme.palette.accent2 ?? "#8a1f1f"
    readonly property color highlight: theme.palette.highlight ?? "#f0c8c8"
    readonly property color text: theme.palette.text ?? "#e6b8b8"
    readonly property color error: theme.palette.error ?? "#ff4a4a"
    readonly property string fontLabel: theme.fonts.label ?? "monospace"
    readonly property string fontTitle: theme.fonts.title ?? "sans-serif"
    readonly property string fontMono: theme.fonts.mono ?? "monospace"
    readonly property bool crt: theme.style.crt ?? false

    // Fonts from your home folder aren't visible to the greeter user, so
    // install.sh copies them here. Loading one makes its family name usable.
    FontLoader { source: "file:///var/lib/rice-greeter/fonts/Doto.ttf" }

    // ---- sessions (Hyprland, Plasma, ...) ---------------------------------
    property var sessions: []        // [{ name, exec, desktop }]
    property int sessionIndex: 0
    readonly property var session: sessions[sessionIndex] ?? { name: "Hyprland", exec: "start-hyprland", desktop: "Hyprland" }

    Process {
        running: true
        command: ["sh", "-c",
            "for f in /usr/share/wayland-sessions/*.desktop; do " +
            "  [ -f \"$f\" ] || continue; " +
            "  n=$(grep -m1 '^Name=' \"$f\" | cut -d= -f2-); " +
            "  e=$(grep -m1 '^Exec=' \"$f\" | cut -d= -f2-); " +
            "  d=$(grep -m1 '^DesktopNames=' \"$f\" | cut -d= -f2- | cut -d';' -f1); " +
            "  [ -n \"$n\" ] && [ -n \"$e\" ] && printf '%s\\t%s\\t%s\\n' \"$n\" \"$e\" \"$d\"; " +
            "done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = []
                for (const line of text.split("\n")) {
                    const [name, exec, desktop] = line.split("\t")
                    if (name && exec) list.push({ name, exec: exec.replace(/ ?%[a-zA-Z]/g, ""), desktop: desktop ?? "" })
                }
                // Plain Hyprland first: it's what you use every day.
                list.sort((a, b) => score(b) - score(a))
                root.sessions = list
                root.sessionIndex = 0
            }
            function score(s) {
                const n = s.name.toLowerCase()
                return n.includes("hyprland") ? (n.includes("uwsm") ? 1 : 2) : 0
            }
        }
    }

    function nextSession(step) {
        if (sessions.length > 0) sessionIndex = (sessionIndex + step + sessions.length) % sessions.length
    }

    // ---- login ------------------------------------------------------------
    function submit(pw) {
        if (preview) { message = "preview: not logging in"; failed = true; return }
        if (busy || pw === "") return
        password = pw
        busy = true
        failed = false
        message = ""
        Greetd.createSession(user)
    }

    Connections {
        target: Greetd
        function onAuthMessage(msg, error, responseRequired, echoResponse) {
            if (responseRequired) {
                Greetd.respond(root.password)
                root.password = ""
            } else if (msg !== "") {
                root.message = msg
                root.failed = error
            }
        }
        function onAuthFailure(msg) {
            root.busy = false
            root.failed = true
            root.message = "wrong password"
            root.password = ""
        }
        function onError(err) {
            Greetd.cancelSession()
            root.busy = false
            root.failed = true
            root.message = err
            root.password = ""
        }
        function onReadyToLaunch() {
            root.message = "starting " + root.session.name
            launchTimer.start()
        }
    }

    // A short pause so the "starting" text is seen; greetd wants us gone soon after launch.
    Timer {
        id: launchTimer
        interval: 250
        onTriggered: {
            const env = ["XDG_SESSION_TYPE=wayland"]
            if (root.session.desktop) env.push("XDG_CURRENT_DESKTOP=" + root.session.desktop)
            // greetd joins the command words with spaces and runs them through
            // a shell (after sourcing /etc/profile), so pass the Exec line as one
            // string. Wrapping it in `sh -c` breaks: the words get split again.
            Greetd.launch([root.session.exec], env)
        }
    }

    // ---- screens ----------------------------------------------------------
    // The login box goes on the Samsung; every screen gets the wallpaper.
    function isMain(screen) {
        const all = Quickshell.screens
        for (let i = 0; i < all.length; i++)
            if ((all[i].model ?? "").includes("Odyssey")) return all[i] === screen
        return screen === all[0]
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            readonly property bool main: root.isMain(modelData)
            screen: modelData
            color: root.bg
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "rice-greeter"
            WlrLayershell.keyboardFocus: main ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Image {
                anchors.fill: parent
                source: root.wallpaper
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }
            // Darken the wallpaper so the text stands out.
            Rectangle { anchors.fill: parent; color: Qt.alpha(root.bg, win.main ? 0.55 : 0.35) }

            // CRT scanlines for themes that want them.
            Canvas {
                anchors.fill: parent
                visible: root.crt
                opacity: 0.18
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.fillStyle = "#000000"
                    for (let y = 0; y < height; y += 3) ctx.fillRect(0, y, width, 1)
                }
            }

            Loader {
                anchors.fill: parent
                active: win.main
                sourceComponent: loginBox
            }
        }
    }

    SystemClock { id: clock; precision: SystemClock.Minutes }

    Component {
        id: loginBox

        Item {
            Column {
                anchors.centerIn: parent
                spacing: 18
                width: 460

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(clock.date, "HH:mm")
                    color: root.accent
                    font.family: root.fontLabel
                    font.pixelSize: 120
                    font.weight: Font.Black
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(clock.date, "dddd d MMMM").toUpperCase()
                    color: root.text
                    font.family: root.fontTitle
                    font.pixelSize: 22
                    font.letterSpacing: 3
                }

                Item { width: 1; height: 30 }

                Text {
                    text: "[ " + root.user.toUpperCase() + " ]"
                    color: root.accent
                    font.family: root.fontLabel
                    font.pixelSize: 18
                    font.weight: Font.Black
                    font.letterSpacing: 1
                }

                Rectangle {
                    width: parent.width
                    height: 52
                    color: Qt.alpha(root.surface, 0.85)
                    border.width: 2
                    border.color: root.failed ? root.error : (field.activeFocus ? root.accent : root.accent2)
                    radius: 4

                    TextInput {
                        id: field
                        anchors.fill: parent
                        anchors.margins: 14
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "■"
                        color: root.highlight
                        selectionColor: root.accent2
                        font.family: root.fontMono
                        font.pixelSize: 20
                        focus: true
                        enabled: !root.busy
                        Component.onCompleted: forceActiveFocus()

                        onAccepted: { root.submit(text); text = "" }
                        onTextChanged: if (text !== "") root.failed = false
                        Keys.onUpPressed: root.nextSession(-1)
                        Keys.onDownPressed: root.nextSession(1)
                        Keys.onEscapePressed: if (root.preview) Qt.quit(); else text = ""
                    }
                    Text {
                        anchors.fill: field
                        verticalAlignment: Text.AlignVCenter
                        visible: field.text === ""
                        text: root.busy ? "checking..." : "password"
                        color: Qt.alpha(root.text, 0.5)
                        font.family: root.fontMono
                        font.pixelSize: 18
                    }
                }

                Text {
                    width: parent.width
                    height: 22
                    text: root.message
                    color: root.failed ? root.error : root.text
                    font.family: root.fontMono
                    font.pixelSize: 15
                    wrapMode: Text.Wrap
                }

                // Session: click or Up/Down to change.
                Text {
                    text: "SESSION  ‹ " + root.session.name + " ›"
                    color: root.text
                    font.family: root.fontLabel
                    font.pixelSize: 16
                    font.weight: Font.Black
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.nextSession(1)
                    }
                }
            }

            // Power buttons, bottom right.
            Row {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 32
                spacing: 24

                Repeater {
                    model: [
                        { label: "[ REBOOT ]", cmd: ["systemctl", "reboot"] },
                        { label: "[ POWER OFF ]", cmd: ["systemctl", "poweroff"] }
                    ]
                    Text {
                        required property var modelData
                        text: modelData.label
                        color: hover.containsMouse ? root.highlight : root.accent
                        font.family: root.fontLabel
                        font.pixelSize: 16
                        font.weight: Font.Black
                        MouseArea {
                            id: hover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (!root.preview) Quickshell.execDetached(parent.modelData.cmd)
                        }
                    }
                }
            }
        }
    }
}
