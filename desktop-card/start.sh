#!/bin/sh
# (Re)starts only this widget and its click helper; other Conky windows are left alone.
D="$HOME/.config/conky/desktop-card"
sleep "${1:-0}"
pkill -u "$(id -u)" -f "^conky -c $D/desktop-card.conf" 2>/dev/null
pkill -u "$(id -u)" -f "^/bin/bash $D/clicks.sh" 2>/dev/null
R="${XDG_RUNTIME_DIR:-$D}/desktop-card"
mkdir -p "$R"; chmod 700 "$R"; rm -f "$R/clicks"
sleep 0.5
W="$HOME/.config/conky/screen-fit/watch.sh"
[ -x "$W" ] && nohup "$W" >/dev/null 2>&1 &
nohup "$D/clicks.sh" >/dev/null 2>&1 &
nohup conky -c "$D/desktop-card.conf" >/dev/null 2>&1 &
