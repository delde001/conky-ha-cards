#!/bin/bash
# Makes the cards clickable. At every click it checks where the pointer is, and
# only acts if the topmost thing there is this widget.
D=$(cd "$(dirname "$0")" && pwd)
F="${XDG_RUNTIME_DIR:-$D}/desktop-card/clicks"

open_monitor() {
  local cmd
  cmd=$(sed -n 's/^ *on_click *= *"\([^"]*\)".*/\1/p' "$D/settings.lua" | head -n 1)
  grep -q '^ *on_click *=' "$D/settings.lua" || cmd=superlight    # settings from an older version
  if [ "$cmd" = superlight ] && ! command -v superlight >/dev/null; then cmd=gnome-system-monitor; fi
  [ -n "$cmd" ] && setsid sh -c "$cmd" >/dev/null 2>&1 &
}

on_click() {   # $1 = mouse button
  [ -s "$F" ] || return
  local X Y SCREEN WINDOW WIDTH HEIGHT px py under widget action arg
  eval "$(xdotool getmouselocation --shell 2>/dev/null)"
  px=$X py=$Y under=$WINDOW
  widget=$(xdotool search --name '^desktop-card$' 2>/dev/null | tail -n 1)
  [ -n "$widget" ] || return
  # some window managers wrap a window in frames: accept those too
  local w=$widget n=0
  while [ "$w" != "$under" ]; do
    w=$(xwininfo -int -id "$w" -children 2>/dev/null | awk '/Parent window id:/ { print $4 }')
    n=$((n + 1))
    [ -n "$w" ] && [ "$w" != 0 ] && [ $n -lt 6 ] || return
  done
  eval "$(xdotool getwindowgeometry --shell "$widget" 2>/dev/null)"
  read -r action arg < <(LC_ALL=C awk -v x="$((px - X))" -v y="$((py - Y))" -v b="$1" '
    NR == 1 { x /= $1; y /= $1; next }
    b == $5 && x >= $1 && x <= $3 && y >= $2 && y <= $4 { print $6, $7; exit }' "$F")
  case $action in
    "") ;;
    monitor) open_monitor;;
    web) case "$arg" in https://*|http://*|obsidian://*) setsid xdg-open "$arg" >/dev/null 2>&1 & esac;;
    play-pause|previous|next) timeout 1 playerctl -p "$arg" "$action" >/dev/null 2>&1;;
    *) "$D/actions.sh" "$action" "$arg" >/dev/null 2>&1 &
  esac
}

stdbuf -oL xinput test-xi2 --root "Virtual core pointer" 2>/dev/null |
while read -r a b c d; do
  if [ "$a" = EVENT ]; then ev=$d
  elif [ "$a" = detail: ] && [ "$ev" = "(RawButtonPress)" ]; then
    ev=
    case $b in 1|3) on_click "$b";; esac
  fi
done
