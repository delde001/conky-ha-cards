#!/bin/sh
set -e
src=$(cd "$(dirname "$0")" && pwd)
dir="$HOME/.config/conky/ha-energy"
command -v conky >/dev/null || { echo "Conky is not installed. Debian/Ubuntu/Mint: sudo apt install conky-all"; exit 1; }
command -v curl  >/dev/null || { echo "curl is not installed. Debian/Ubuntu/Mint: sudo apt install curl"; exit 1; }
conky --version | grep -qi cairo || { echo "This Conky has no Lua/Cairo support. Debian/Ubuntu/Mint: sudo apt install conky-all"; exit 1; }
fc-list 2>/dev/null | grep -q "Inter" || echo "Note: the Inter font is missing, so another font will be used (sudo apt install fonts-inter)."

mkdir -p "$dir"; chmod 700 "$dir"
# On an update, remember the battery line choices made in the old version.
always=; nopump=
if [ -f "$dir/ha-energy.lua" ]; then
  grep -q 'id = "battery_.*always = true' "$dir/ha-energy.lua" && always=1
  grep -q '^  -- send("battery_pump"' "$dir/ha-energy.lua" && nopump=1
fi
cp "$src/ha-energy.conf" "$src/ha-energy.lua" "$src/forecast.lua" \
  "$src/weather.lua" "$src/weather-icons.lua" "$src/fetch.sh" "$src/clicks.sh" "$src/start.sh" "$dir/"
[ -f "$dir/settings.lua" ] || cp "$src/settings.lua" "$dir/"
[ -f "$dir/forecast-settings.lua" ] || cp "$src/forecast-settings.lua" "$dir/"
[ -f "$dir/weather-settings.lua" ] || cp "$src/weather-settings.lua" "$dir/"
[ -z "$always" ] || sed -i '/id = "battery_/s/col = C.battery, p/col = C.battery, always = true, p/' "$dir/ha-energy.lua"
[ -z "$nopump" ] || sed -i 's/^  send("battery_pump"/  -- send("battery_pump"/' "$dir/ha-energy.lua"
chmod +x "$dir/fetch.sh" "$dir/clicks.sh" "$dir/start.sh"

umask 077
if [ ! -s "$dir/url" ]; then
  printf 'Home Assistant address [http://homeassistant.local:8123]: '; read -r url || true
  url=${url:-http://homeassistant.local:8123}
  case "$url" in http://*|https://*) ;; *) url="http://$url";; esac
  printf '%s\n' "$url" > "$dir/url"
fi
if [ ! -s "$dir/token" ]; then
  printf 'Long-lived access token (stays hidden while you paste): '
  stty -echo 2>/dev/null || true; read -r token || true; stty echo 2>/dev/null || true; echo
  printf '%s\n' "$token" > "$dir/token"
fi
chmod 600 "$dir/url" "$dir/token"

a=
if [ ! -f "$HOME/.config/autostart/ha-energy.desktop" ]; then
  printf 'Start the widget when you log in? [y/N] '; read -r a || true
fi
case "$a" in [yY]*)
  mkdir -p "$HOME/.config/autostart"
  printf '[Desktop Entry]\nType=Application\nName=HA energy widget\nExec=sh -c "sleep 8; exec %s/start.sh"\n' "$dir" > "$HOME/.config/autostart/ha-energy.desktop";;
esac
nohup "$dir/start.sh" >/dev/null 2>&1 &
echo "Widget started. Change its look in $dir/settings.lua and the other *-settings.lua files, then run $dir/start.sh"
