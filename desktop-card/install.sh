#!/bin/sh
set -e
src=$(cd "$(dirname "$0")" && pwd)
dir="$HOME/.config/conky/desktop-card"
auto="$HOME/.config/autostart"
command -v conky >/dev/null || { echo "Conky is not installed: sudo apt install conky-all"; exit 1; }
conky --version | grep -qi cairo || { echo "This Conky has no Lua/Cairo support: sudo apt install conky-all"; exit 1; }
for p in udisksctl zenity playerctl xdotool xinput; do
  command -v $p >/dev/null || echo "Note: $p is missing, so some clicks or cards will not work: sudo apt install $p" | sed "s/install udisksctl/install udisks2/"
done
fc-list 2>/dev/null | grep -q "Inter" || echo "Note: the Inter font is missing: sudo apt install fonts-inter"

mkdir -p "$dir"
cp "$src/desktop-card.conf" "$src/desktop-card.lua" "$src/icons.lua" "$src/drives.lua" "$src/messages.lua" \
  "$src/mail.sh" "$src/mail-setup.sh" \
  "$src/clicks.sh" "$src/actions.sh" "$src/start.sh" "$dir/"
[ -f "$dir/settings.lua" ] || cp "$src/settings.lua" "$dir/"
[ -f "$dir/drives-settings.lua" ] || cp "$src/drives-settings.lua" "$dir/"
[ -f "$dir/links-settings.lua" ] || cp "$src/links-settings.lua" "$dir/"
[ -f "$dir/messages-settings.lua" ] || cp "$src/messages-settings.lua" "$dir/"
chmod +x "$dir/mail.sh" "$dir/mail-setup.sh" "$dir/actions.sh" "$dir/clicks.sh" "$dir/start.sh"

keys=org.nemo.desktop
if command -v gsettings >/dev/null && [ "$(gsettings get $keys volumes-visible 2>/dev/null)" = true ]; then
  printf 'Hide the drive and trash icons on the desktop? [y/N] '
  a=; read -r a || true
  case "$a" in [yY]*)
    gsettings set $keys volumes-visible false
    gsettings set $keys trash-icon-visible false
    echo "Hidden. To get them back: gsettings set $keys volumes-visible true";;
  esac
fi
if [ ! -f "$auto/desktop-card.desktop" ]; then
  printf 'Start the new widget when you log in? [y/N] '
  a=; read -r a || true
  case "$a" in [yY]*)
    mkdir -p "$auto"
    printf '[Desktop Entry]\nType=Application\nName=Desktop card widget\nExec=%s/start.sh 8\n' "$dir" > "$auto/desktop-card.desktop";;
  esac
fi
if [ ! -d "$dir/accounts" ]; then
  printf 'Set up the unread counts for the messages card now? [y/N] '
  a=; read -r a || true
  case "$a" in [yY]*) "$dir/mail-setup.sh" || true;; esac
fi
"$dir/start.sh"
echo "Widget started. Change its look in $dir/settings.lua, then run $dir/start.sh"
