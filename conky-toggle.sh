#!/bin/bash
# Switches the Conky cards between desktop level and in front of all windows.
# Bind it to a key: Keyboard > Shortcuts > Custom Shortcuts.
command -v wmctrl >/dev/null || { notify-send "Conky cards" "Please install wmctrl: sudo apt install wmctrl" 2>/dev/null; exit 1; }
mapfile -t wins < <(wmctrl -lx | awk 'tolower($3) ~ /conky/ { print $1 }')
[ ${#wins[@]} -gt 0 ] || exit 1

from=above to=below
for w in "${wins[@]}"; do
  # if any card is at desktop level, bring them all to the front
  xprop -id "$w" _NET_WM_STATE | grep -q BELOW && from=below to=above
done
for w in "${wins[@]}"; do
  wmctrl -i -r "$w" -b remove,$from
  wmctrl -i -r "$w" -b add,$to
done
