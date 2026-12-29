#!/bin/sh
# Installs or updates both widgets and the automatic sizing they share.
src=$(cd "$(dirname "$0")" && pwd)
C="$HOME/.config/conky"
command -v conky >/dev/null || { echo "Please install these first: sudo apt install conky-all curl fonts-inter playerctl xdotool xinput udisks2 zenity x11-xserver-utils x11-utils wmctrl"; exit 1; }
command -v xrandr >/dev/null || { echo "Please install this first: sudo apt install x11-xserver-utils"; exit 1; }

mkdir -p "$C/screen-fit"
cp "$src"/screen-fit/screen.lua "$src"/screen-fit/*.sh "$C/screen-fit/"
chmod +x "$C"/screen-fit/*.sh
mkdir -p "$HOME/.local/bin"
cp "$src/conky-toggle.sh" "$HOME/.local/bin/"; chmod +x "$HOME/.local/bin/conky-toggle.sh"
for p in wmctrl:wmctrl xprop:x11-utils; do
  command -v "${p%%:*}" >/dev/null || echo "Note: ${p%%:*} is missing, so the key to raise the cards will not work: sudo apt install ${p#*:}"
done
if [ ! -f "$C/screen-fit/screens.lua" ]; then
  cp "$src/screen-fit/screens.lua" "$C/screen-fit/"
  # On an ordinary display, start from the size that is in use now.
  old=$(sed -n 's/^ *scale = \([0-9.]*\).*/\1/p' "$C/desktop-card/settings.lua" 2>/dev/null | head -n 1)
  ordinary=$(xrandr --current --listmonitors | sed -n 's#^ *0: [^ ]* \([0-9]*\)/\([0-9]*\)x.*#\1 \2#p' |
    LC_ALL=C awk '$2 > 0 { d = $1 / $2 * 25.4; if (d > 95 && d < 125) printf "%.4f", 110 / d }')
  if [ -n "$old" ] && [ -n "$ordinary" ]; then
    size=$(LC_ALL=C awk -v a="$old" -v b="$ordinary" 'BEGIN { printf "%.3f", a * b + 0.002 }')
    sed -i "s/^  size = [0-9.]*/  size = $size/" "$C/screen-fit/screens.lua"
  fi
fi
pkill -u "$(id -u)" -f "^/bin/bash $C/screen-fit/watch.sh"

for w in "ha-energy:Home Assistant cards" "desktop-card:clock, computer, messages and drives cards"; do
  dir=${w%%:*} name=${w#*:}
  if [ ! -d "$C/$dir" ]; then
    printf '\nInstall the %s on this computer? [Y/n] ' "$name"; a=; read -r a || true
    case "$a" in [nN]*) continue;; esac
  fi
  printf '\n== %s\n' "$name"
  sh "$src/$dir/install.sh" || echo "The $name were not installed."
done
echo; "$C/screen-fit/show.sh"
echo "To change sizes per display: $C/screen-fit/screens.lua, then run $C/screen-fit/restart.sh"
echo "To bring the cards to the front with a key, add a custom shortcut with this command: $HOME/.local/bin/conky-toggle.sh"
