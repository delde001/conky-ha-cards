#!/bin/sh
# (Re)starts only this widget; other Conky windows are left alone.
dir="$HOME/.config/conky/ha-energy"
pkill -u "$(id -u)" -f "^conky -c $dir/ha-energy.conf" 2>/dev/null && sleep 0.5
W="$HOME/.config/conky/screen-fit/watch.sh"
[ -x "$W" ] && nohup "$W" >/dev/null 2>&1 &
pkill -u "$(id -u)" -f "^/bin/bash $dir/clicks.sh" 2>/dev/null
nohup "$dir/clicks.sh" >/dev/null 2>&1 &
exec conky -c "$dir/ha-energy.conf"
