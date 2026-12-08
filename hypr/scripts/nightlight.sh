#!/bin/sh
if pgrep -x hyprsunset > /dev/null; then
  pkill -x hyprsunset
  notify-send "Night light off" "☀"
else
  hyprsunset -t 3200 --gamma 80 &
  notify-send "Night light on" "🌙"
fi
