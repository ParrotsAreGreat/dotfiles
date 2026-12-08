#!/bin/sh
choice=$(printf "󰍃  Log out\n󰜉  Restart\n󰐥  Shut down\n󰖔  Sleep" | rofi -dmenu -i -p "✿")

case "$choice" in
    *"Log out")   hyprctl dispatch 'hl.dsp.exit()' ;;
    *"Restart")   systemctl reboot ;;
    *"Shut down") systemctl poweroff ;;
    *"Sleep")     systemctl suspend ;;
esac
