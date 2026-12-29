# Conky Home Cards

Two matching Conky widgets for a Linux desktop: Home Assistant energy, prices and weather on the right, and clock, music, computer, messages and drives on the left. Drawn with Lua and Cairo, clickable, and sized to fit your display.

![Both widgets on a desktop](docs/screenshot.png)

*Example values.*

## What it shows

**Home Assistant (right)**

- **Energy flow:** solar, grid, house, heat pump and battery, with dots that move faster when more power flows
- **Price and solar:** electricity price per hour for today and tomorrow, with the solar forecast
- **Weather:** current conditions, a 24-hour rain graph that folds away when it stays dry, and six days ahead

**Desktop (left)**

- **Clock and music:** play, pause, previous and next for any player that `playerctl` knows
- **Computer:** CPU, memory, disk, network graph, uptime and busiest program. A click opens a system monitor
- **Messages:** buttons for Gmail, Proton Mail, Marktplaats and Tweakers, with optional unread counts
- **Links:** an optional second row for your own web pages or `obsidian://` links
- **Drives and trash:** open, mount and eject drives. NVMe and system drives are never shown

## Requirements

- Linux with an **X11** session. Made for Linux Mint Cinnamon and tested with Conky 1.19; other desktops may need small changes. Wayland is not supported.
- For the right widget: Home Assistant with a long-lived access token

```
sudo apt install conky-all curl fonts-inter playerctl xdotool xinput udisks2 zenity x11-xserver-utils x11-utils wmctrl
```

## Install

1. Download or clone this repository.
2. Put your own sensors in `ha-energy/settings.lua`, `forecast-settings.lua` and `weather-settings.lua`. Use `""` for a sensor you don't have.
3. In Home Assistant, create a token: your profile > Security > Long-lived access tokens.
4. Run the installer. It asks which widgets you want:

```
sh install.sh
```

Run it again to update. It keeps your settings, so after the first install you change the files in `~/.config/conky/`, not the ones in this folder.

## Sensors

| Card | Works with |
|---|---|
| Energy flow | Any power sensor in W or kW. Grid: + is import, - is export. Battery: + is charging, - is discharging |
| Price | [Zonneplan ONE](https://github.com/fsaris/home-assistant-zonneplan-one): a `forecast` attribute with `start_date` and `price_tax_included.amount` |
| Solar forecast | [Solcast PV Forecast](https://github.com/BJReplay/ha-solcast-solar): a `detailedForecast` attribute with `period_start` and `pv_estimate` |
| Weather | Any `weather` entity with a daily forecast |
| Rain graph | Buienalarm and Buienradar hourly sensors (Netherlands and Belgium) |

The flow lines are an estimate, because sensors don't say which watt went where: solar is used first, then the battery, and the grid covers the rest. The numbers in the circles are the real sensor values.

To use another price or solar source, change `read()` in `ha-energy/forecast.lua`.

## Settings

All of these are in `~/.config/conky/`:

| File | What it sets |
|---|---|
| `screen-fit/screens.lua` | Size, and per display: scale, position and hidden cards |
| `ha-energy/settings.lua` | Sensors, labels, transparency, page that opens on a click |
| `ha-energy/forecast-settings.lua` | Price limits and colours |
| `ha-energy/weather-settings.lua` | Weather and rain, including all words on the card |
| `desktop-card/settings.lua` | Clock, music and computer |
| `desktop-card/messages-settings.lua` | Message buttons |
| `desktop-card/links-settings.lua` | Your own links |
| `desktop-card/drives-settings.lua` | Drives and trash |

Restart both widgets after a change with `~/.config/conky/screen-fit/restart.sh`.

**Bring the cards to the front with a key:** add a custom keyboard shortcut with the full path to `~/.local/bin/conky-toggle.sh`.

## Privacy

- Your Home Assistant address and token, and any mail passwords, are stored as plain text in `~/.config/conky/`, readable only by your user. Don't share or publish that folder.
- Unread counts are optional. The script only asks the mail server for numbers and doesn't open mail or mark it as read. Gmail needs an app password; Proton needs Proton Mail Bridge.

## Credits

- Icons: [Material Design Icons](https://pictogrammers.com/library/mdi/) by Pictogrammers, Apache License 2.0
- Built together with Claude, by Anthropic

## License

[MIT](LICENSE)
