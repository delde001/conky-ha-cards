#!/bin/bash
# Restarts the running widgets when the display changes, for example after
# docking a laptop. Started by the widgets; only one copy runs at a time.
C="$HOME/.config/conky"
exec 9> "${XDG_RUNTIME_DIR:-$C/screen-fit}/conky-screen-fit.lock"
flock -n 9 || exit 0
display() { xrandr --current --listmonitors 2>/dev/null | grep '^ '; }
running() { for w in ha-energy desktop-card; do pgrep -u "$(id -u)" -f "^conky -c $C/$w/$w.conf" >/dev/null && echo $w; done; }

now=$(display) idle=0 active=$(running)
while sleep 4 9>&-; do
  new=$(display)
  if [ -n "$new" ] && [ "$new" != "$now" ]; then
    sleep 3 9>&-                             # let the desktop finish switching
    [ "$(display)" = "$new" ] || continue
    now=$new
    for w in $active; do setsid "$C/$w/start.sh" 9>&- >/dev/null 2>&1 & done
    sleep 4 9>&-
    continue
  fi
  [ -n "$new" ] || continue                  # no display right now: wait
  active=$(running)
  if [ -n "$active" ]; then idle=0; else idle=$((idle + 1)); fi
  [ $idle -lt 5 ] || exit 0                  # widgets were stopped, so stop too
done
