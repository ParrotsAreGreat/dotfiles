# Login screen (greetd + Hyprland + Quickshell)

Replaces Plasma Login Manager. greetd starts a small Hyprland as the `greeter`
user (`hyprland.lua`, same monitor layout as the desktop so the mouse moves the
right way), which shows `quickshell/shell.qml`. After login the greeter quits
and greetd starts your session (Hyprland, or Plasma from the session picker).

The look follows the active rice theme: `rice apply` writes
`/var/lib/rice-greeter/theme.json` and copies the wallpaper there.

## 1. Safety first

    sudo snapper list-configs

If there's a `root` config:

    sudo snapper -c root create -d "before greetd"

Check that a text login works, so you have a way back if the screen breaks:
press Ctrl+Alt+F3, log in as yourself, type `exit`, then go back with
Ctrl+Alt+F1 (or F2).

## 2. Install (nothing switches yet)

    sudo pacman -S greetd
    bash ~/dotfiles/greeter/install.sh

## 3. Preview on your desktop

    qs -p ~/dotfiles/greeter/quickshell/shell.qml

Login is off in the preview. Esc closes it.

## 4. Switch

    sudo systemctl disable plasmalogin.service
    sudo systemctl enable greetd.service
    reboot

## Going back

From the login screen, or from a text login (Ctrl+Alt+F3) if it's broken:

    sudo systemctl disable greetd.service
    sudo systemctl enable plasmalogin.service
    reboot

Logs if something goes wrong: `journalctl -b -u greetd`, and Hyprland's own
log under the greeter's home (`getent passwd greeter` shows where).

## Keys

Type the password and press Enter. Up/Down (or a click) changes the session.
REBOOT and POWER OFF are bottom right.
