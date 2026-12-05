#!/usr/bin/env bash
cava -p ~/.config/eww/cava.conf 2>/dev/null \
  | sed -u 's/\x1b\][^\x07]*\x07//g; s/;$//; s/;/,/g; s/.*/[&]/'
