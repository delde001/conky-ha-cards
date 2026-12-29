#!/bin/sh
# Shows the detected display and the size the widgets choose for it.
f=$(mktemp); trap 'rm -f "$f"' EXIT
cat > "$f" <<'LUA'
local S = { monitor = 0, scale = 1, gap_x = 40, gap_y = 60 }
local m, dpi, fits = dofile(os.getenv("HOME") .. "/.config/conky/screen-fit/screen.lua")(S)
if m then print(string.format("Display %dx%d, %.0f dpi: scale %.2f (largest that fits: %.2f)", m.w, m.h, dpi, S.scale, fits))
else print("Automatic sizing is off, or no display was found.") end
conky.config = { out_to_x = false, out_to_console = false, total_run_times = 1, update_interval = 0.1 }
conky.text = ""
LUA
conky -c "$f" 2>/dev/null | grep -E 'Display|Automatic'
