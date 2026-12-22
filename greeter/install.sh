#!/usr/bin/env bash
# Installs the rice login screen files. Run it as yourself (NOT with sudo):
#     bash ~/dotfiles/greeter/install.sh
# It asks for your password for the few steps that need root.
#
# It does NOT switch the login manager. Plasma Login Manager stays in charge
# until you run the switch commands in greeter/README.md yourself.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
me="$(id -un)"
lib=/var/lib/rice-greeter
etc=/etc/greetd/rice-greeter

if [[ $EUID -eq 0 ]]; then
    echo "Run this as yourself, not with sudo." >&2
    exit 1
fi
for cmd in greetd qs; do
    command -v "$cmd" >/dev/null || { echo "$cmd isn't installed (sudo pacman -S greetd)." >&2; exit 1; }
done
if command -v start-hyprland >/dev/null; then
    hyprland="start-hyprland --"
else
    hyprland="Hyprland"
fi
if ! getent passwd greeter >/dev/null; then
    echo "There's no 'greeter' user. Reinstall greetd: sudo pacman -S greetd" >&2
    exit 1
fi
# The greeter user's home is / on Arch, which Hyprland can't write to, so the
# login screen gets its own folder (set as HOME in config.toml). Never touch
# the real home: chowning / would be a disaster.
greeter_home=/var/lib/rice-greeter-home

echo ":: $lib (yours, readable by the greeter: theme, wallpaper, fonts, cursor)"
sudo install -d -o "$me" -g "$me" -m 755 "$lib" "$lib/fonts" "$lib/icons"
if [[ -f ~/.local/share/fonts/Doto.ttf ]]; then
    cp -f ~/.local/share/fonts/Doto.ttf "$lib/fonts/Doto.ttf"
else
    echo "   note: ~/.local/share/fonts/Doto.ttf not found, the clock uses a fallback font"
fi
if [[ -d ~/.local/share/icons/Bibata-Modern-Loji ]]; then
    rm -rf "$lib/icons/Bibata-Modern-Loji"
    cp -r ~/.local/share/icons/Bibata-Modern-Loji "$lib/icons/"
else
    echo "   note: Bibata-Modern-Loji cursor not found, the greeter uses the default cursor"
fi

echo ":: $greeter_home (the login screen's own HOME, for Hyprland and Quickshell)"
sudo install -d -o greeter -g greeter -m 700 "$greeter_home"

echo ":: $etc (Hyprland + Quickshell config for the login screen)"
sudo install -d -m 755 "$etc"
sed "s/@USER@/$me/" "$here/hyprland.lua" | sudo tee "$etc/hyprland.lua" >/dev/null
sudo install -m 644 "$here/quickshell/shell.qml" "$etc/shell.qml"

echo ":: /etc/greetd/config.toml"
if [[ -f /etc/greetd/config.toml ]]; then
    backup="/etc/greetd/config.toml.bak-$(date +%Y%m%d-%H%M%S)"
    sudo cp /etc/greetd/config.toml "$backup"
    echo "   old file saved as $backup"
fi
sed "s|@HYPRLAND@|$hyprland|" "$here/config.toml" | sudo tee /etc/greetd/config.toml >/dev/null

echo ":: theme + wallpaper for the login screen"
current="$(~/.cargo/bin/rice current 2>/dev/null || true)"
if [[ -n "$current" && "$current" != "none yet" ]]; then
    ~/.cargo/bin/rice apply "$current" | grep -E "greeter|warning" || true
fi

echo
echo "Done. Nothing is switched yet: see 'Switch' in greeter/README.md."
