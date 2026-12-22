// Lock screen: Super+L. Same look as the login screen (greeter/), drawn on
// every monitor through the Wayland session-lock protocol, so nothing behind
// it can be seen or clicked. Type your password and press Enter.
//
// If Quickshell ever crashes while locked, Hyprland keeps the screen covered.
// To get back in: Ctrl+Alt+F3, log in, then run
//   WAYLAND_DISPLAY=wayland-1 qs -c rice -d
//   qs -c rice ipc call rice lock
// (`ls /run/user/1000` shows the right wayland-N), go back with Ctrl+Alt+F1
// and unlock. hyprland.lua allows a new lock app to take over.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam

Scope {
    id: lockScope

    property string message: ""
    property bool failed: false
    property bool busy: false
    property string password: ""
    readonly property string user: Quickshell.env("USER") ?? ""

    function lock() {
        message = ""
        failed = false
        sessionLock.locked = true
    }

    function submit(pw) {
        if (busy || pw === "") return
        password = pw
        busy = true
        failed = false
        message = ""
        if (!pam.start()) {
            busy = false
            failed = true
            message = "couldn't start PAM"
        }
    }

    // Checks the password the same way a text login does (/etc/pam.d/login).
    PamContext {
        id: pam
        config: "login"
        onResponseRequiredChanged: {
            if (responseRequired) {
                respond(lockScope.password)
                lockScope.password = ""
            }
        }
        onPamMessage: if (messageIsError) lockScope.message = message
        onCompleted: result => {
            lockScope.busy = false
            lockScope.password = ""
            if (result === PamResult.Success) {
                sessionLock.locked = false
            } else {
                lockScope.failed = true
                lockScope.message = result === PamResult.MaxTries ? "too many tries, wait a bit" : "wrong password"
            }
        }
    }

    SystemClock { id: clock; precision: SystemClock.Minutes }

    WlSessionLock {
        id: sessionLock

        WlSessionLockSurface {
            id: surface
            color: Theme.bg
            // Login box on the Samsung (or the first screen); the rest just show the wallpaper.
            readonly property bool main: {
                const all = Quickshell.screens
                for (let i = 0; i < all.length; i++)
                    if ((all[i].model ?? "").includes("Odyssey")) return all[i] === surface.screen
                return surface.screen === all[0]
            }

            Image {
                anchors.fill: parent
                source: "file://" + Quickshell.env("HOME") + "/.local/state/rice/wallpaper"
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }
            Rectangle { anchors.fill: parent; color: Qt.alpha(Theme.bg, surface.main ? 0.6 : 0.4) }
            Canvas {
                anchors.fill: parent
                visible: Theme.crt
                opacity: 0.18
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.fillStyle = "#000000"
                    for (let y = 0; y < height; y += 3) ctx.fillRect(0, y, width, 1)
                }
            }

            Column {
                visible: surface.main
                anchors.centerIn: parent
                spacing: 18
                width: 460

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(clock.date, "HH:mm")
                    color: Theme.accent
                    font.family: Theme.fontLabel
                    font.pixelSize: 120
                    font.weight: Font.Black
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(clock.date, "dddd d MMMM").toUpperCase()
                    color: Theme.text
                    font.family: Theme.fontTitle
                    font.pixelSize: 22
                    font.letterSpacing: 3
                }
                Item { width: 1; height: 30 }
                Text {
                    text: "[ LOCKED · " + lockScope.user.toUpperCase() + " ]"
                    color: Theme.accent
                    font.family: Theme.fontLabel
                    font.pixelSize: 18
                    font.weight: Font.Black
                    font.letterSpacing: 1
                }
                Rectangle {
                    width: parent.width
                    height: 52
                    radius: 4
                    color: Qt.alpha(Theme.surface, 0.85)
                    border.width: 2
                    border.color: lockScope.failed ? Theme.error : Theme.accent

                    TextInput {
                        id: field
                        anchors.fill: parent
                        anchors.margins: 14
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "■"
                        color: Theme.highlight
                        font.family: Theme.fontMono
                        font.pixelSize: 20
                        focus: surface.main
                        enabled: !lockScope.busy
                        onAccepted: { lockScope.submit(text); text = "" }
                        onTextChanged: if (text !== "") lockScope.failed = false
                        Keys.onEscapePressed: text = ""
                        Component.onCompleted: if (surface.main) forceActiveFocus()
                    }
                    Text {
                        anchors.fill: field
                        verticalAlignment: Text.AlignVCenter
                        visible: field.text === ""
                        text: lockScope.busy ? "checking..." : "password"
                        color: Qt.alpha(Theme.text, 0.5)
                        font.family: Theme.fontMono
                        font.pixelSize: 18
                    }
                }
                Text {
                    width: parent.width
                    text: lockScope.message
                    color: lockScope.failed ? Theme.error : Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: 15
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
