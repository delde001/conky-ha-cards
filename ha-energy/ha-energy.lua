-- Home Assistant energy flow widget for Conky (Lua + Cairo)
require "cairo"
pcall(require, "cairo_xlib")   -- separate module since Conky 1.20

local DIR = os.getenv("HOME") .. "/.config/conky/ha-energy/"
local S = dofile(DIR .. "settings.lua")
local F = dofile(DIR .. "forecast-settings.lua")
local W = dofile(DIR .. "weather-settings.lua")
local fitted_ok, fit = pcall(dofile, os.getenv("HOME") .. "/.config/conky/screen-fit/screen.lua")
if fitted_ok then fit(S, { price = F, weather = W }) end   -- size for this display
S.labels.grid = S.labels.grid or "Grid"
local OUT = (os.getenv("XDG_RUNTIME_DIR") or DIR:sub(1, -2)) .. "/ha-energy-states"

local C = {
  panel = 0x0D141B, node = 0x131D26, text = 0xF1F5F8, muted = 0xB4C1CD, idle = 0x5B6B79,
  solar = 0xF5B942, battery = 0x4FC3A1, house = 0xF0705E, pump = 0x7FB0FF, grid = 0xC9A2F7, warn = 0xFFB37A,
}

-- ---------- data ----------
local val, status, last_ok = {}, "Connecting…", nil

local function sh(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

local ORDER = {}                       -- only the sensors that are filled in
for _, k in ipairs({ "house", "pump", "solar", "battery", "soc", "temp", "grid" }) do
  if (S.entities[k] or "") ~= "" then ORDER[#ORDER + 1] = k end
end
local function has(k) return (S.entities[k] or "") ~= "" end
local function make_fetch(file, ids)
  local a = { sh(DIR .. "fetch.sh"), sh(file) }
  for _, id in ipairs(ids) do a[#a + 1] = sh(id) end
  return table.concat(a, " ") .. " >/dev/null 2>&1 &"
end
local ids = {}
for i, k in ipairs(ORDER) do ids[i] = S.entities[k] end
local fetch_cmd = make_fetch(OUT, ids)

local function read_states()
  local f = io.open(OUT, "r")
  if not f then return end
  local body = f:read("*a"); f:close()
  os.remove(OUT)                       -- each answer is used once

  local i, ok, missing, denied = 0, 0, nil, false
  -- One JSON body plus one "HTTP nnn" line per sensor, in ORDER.
  for json, code in body:gmatch("(.-)\nHTTP (%d+)\n") do
    i = i + 1
    local key = ORDER[i]
    if not key then break end
    if code == "200" then
      ok = ok + 1
      local v = tonumber(json:match('"state"%s*:%s*"([^"]*)"'))
      if v and key ~= "soc" and key ~= "temp" and
         json:match('"unit_of_measurement"%s*:%s*"kW"') then v = v * 1000 end
      val[key] = v                     -- nil for "unavailable"
    elseif code == "401" or code == "403" then denied = true
    elseif code == "404" then missing = missing or key; val[key] = nil end
  end
  if denied then status = "Access token rejected"
  elseif missing then status = "Sensor not found: " .. missing; last_ok = os.time()
  elseif ok == #ORDER then status = nil; last_ok = os.time()
  else
    status = "Home Assistant unreachable"
    if last_ok then status = status .. " since " .. os.date("%H:%M", last_ok) end
  end
end

-- ---------- drawing helpers ----------
local cr, ext

local function color(hex, a)
  cairo_set_source_rgba(cr, math.floor(hex / 65536) / 255,
    math.floor(hex / 256) % 256 / 255, hex % 256 / 255, a or 1)
end

local function font(size, bold)
  cairo_select_font_face(cr, S.font, CAIRO_FONT_SLANT_NORMAL,
    bold and CAIRO_FONT_WEIGHT_BOLD or CAIRO_FONT_WEIGHT_NORMAL)
  cairo_set_font_size(cr, size)
end

local function width(s) cairo_text_extents(cr, s, ext); return ext.x_advance end

local function text(s, x, y, size, col, bold, centered)
  font(size, bold); color(col)
  if centered then x = x - width(s) / 2 end
  cairo_move_to(cr, x, y); cairo_show_text(cr, s)
end

-- number + smaller unit, centred as one piece
local function value(num, unit, cx, y)
  font(25, true); local w1 = width(num)
  font(14, false); local w2 = width(unit)
  local x = cx - (w1 + 4 + w2) / 2
  text(num, x, y, 25, C.text, true)
  text(unit, x + w1 + 4, y, 14, C.text)
end

local function watts(v)
  if not v then return "–", "W" end
  if math.abs(v) >= 9999.5 then return string.format("%.1f", v / 1000), "kW" end
  return string.format("%d", math.floor(v + 0.5)), "W"
end

-- Material Design Icons (Apache 2.0), as SVG paths so no icon font is needed
local ICON = {
  solar = "M3.33 16H11V13H4L3.33 16M13 16H20.67L20 13H13V16M21.11 18H13V22H22L21.11 18M2 22H11V18H2.89L2 22M11 8H13V11H11V8M15.76 7.21L17.18 5.79L19.3 7.91L17.89 9.33L15.76 7.21M4.71 7.91L6.83 5.79L8.24 7.21L6.12 9.33L4.71 7.91M3 2H6V4H3V2M18 2H21V4H18V2M12 7C14.76 7 17 4.76 17 2H7C7 4.76 9.24 7 12 7Z",
  house = "M12 3L2 12H5V20H19V12H22L12 3M11.5 18V14H9L12.5 7V11H15L11.5 18Z",
  grid = "M8.28,5.45L6.5,4.55L7.76,2H16.23L17.5,4.55L15.72,5.44L15,4H9L8.28,5.45M18.62,8H14.09L13.3,5H10.7L9.91,8H5.38L4.1,10.55L5.89,11.44L6.62,10H17.38L18.1,11.45L19.89,10.56L18.62,8M17.77,22H15.7L15.46,21.1L12,15.9L8.53,21.1L8.3,22H6.23L9.12,11H11.19L10.83,12.35L12,14.1L13.16,12.35L12.81,11H14.88L17.77,22M11.4,15L10.5,13.65L9.32,18.13L11.4,15M14.68,18.12L13.5,13.64L12.6,15L14.68,18.12Z",
  battery = "M12 20L5 20V12H2L12 3L14.78 5.5H14V7.17C12.84 7.58 12 8.7 12 10V20M15 9H16V7.5H20V9H21C21.55 9 22 9.45 22 10V21C22 21.55 21.55 22 21 22H15C14.45 22 14 21.55 14 21V10C14 9.45 14.45 9 15 9M16 11V14H20V11H16Z",
  pump = "M19 17C20.21 17 22 16.2 22 14S20.21 11 19 11H17V9H19C21.2 9 22 7.21 22 6C22 3.8 20.21 3 19 3H17V2H16V3H8V2H7V3H2V5H7V7H5C3.79 7 2 7.8 2 10S3.79 13 5 13H7V15H5C3.79 15 2 15.8 2 18S3.79 21 5 21H7V22H8V21H16V22H17V21H22V19H17V17H19M19 13C19.45 13 20 13.19 20 14S19.45 15 19 15H17V13H19M16 11H8V9H16V11M19 5C19.45 5 20 5.2 20 6C20 6.45 19.81 7 19 7H17V5H19M8 5H16V7H8V5M5 11C4.55 11 4 10.81 4 10S4.55 9 5 9H7V11H5M8 13H16V15H8V13M5 19C4.55 19 4 18.81 4 18S4.55 17 5 17H7V19H5M16 19H8V17H16V19Z",
}

-- Handles the absolute commands these icons use: M L H V C S Z
local function parse(d)
  local ops, x, y, cx, cy = {}, 0, 0, nil, nil
  for cmd, args in d:gmatch("(%a)([^%a]*)") do
    local n = {}
    for v in args:gmatch("%-?%d*%.?%d+") do n[#n + 1] = tonumber(v) end
    if cmd == "Z" then ops[#ops + 1] = { "Z" }; cx = nil
    elseif cmd == "H" then x = n[1]; ops[#ops + 1] = { "L", x, y }; cx = nil
    elseif cmd == "V" then y = n[1]; ops[#ops + 1] = { "L", x, y }; cx = nil
    elseif cmd == "M" or cmd == "L" then
      x, y = n[1], n[2]; ops[#ops + 1] = { cmd, x, y }; cx = nil
    else
      if cmd == "S" then
        table.insert(n, 1, cy and 2 * y - cy or y)
        table.insert(n, 1, cx and 2 * x - cx or x)
      end
      ops[#ops + 1] = { "C", n[1], n[2], n[3], n[4], n[5], n[6] }
      cx, cy, x, y = n[3], n[4], n[5], n[6]
    end
  end
  return ops
end
for k, d in pairs(ICON) do ICON[k] = parse(d) end

local function icon(name, cx, top, col)
  cairo_save(cr)
  cairo_translate(cr, cx - 13.2, top); cairo_scale(cr, 1.1, 1.1)
  cairo_new_path(cr)
  for _, o in ipairs(ICON[name]) do
    if o[1] == "M" then cairo_move_to(cr, o[2], o[3])
    elseif o[1] == "L" then cairo_line_to(cr, o[2], o[3])
    elseif o[1] == "C" then cairo_curve_to(cr, o[2], o[3], o[4], o[5], o[6], o[7])
    else cairo_close_path(cr) end
  end
  color(col); cairo_fill(cr); cairo_restore(cr)
end

-- ---------- flow lines ----------
-- A route is a list of corner points; every corner is rounded (radius up to 38).
local function route(...)
  local c = { ... }
  local p = { { c[1][1], c[1][2] } }
  local function dist(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
  for i = 2, #c - 1 do
    local a, m, e = c[i - 1], c[i], c[i + 1]
    local la, le = dist(a, m), dist(e, m)
    local r = math.min(38, i == 2 and la or la / 2, i == #c - 1 and le or le / 2)
    local ax, ay = m[1] + (a[1] - m[1]) / la * r, m[2] + (a[2] - m[2]) / la * r
    local ex, ey = m[1] + (e[1] - m[1]) / le * r, m[2] + (e[2] - m[2]) / le * r
    for k = 0, 16 do
      local t = k / 16; local u = 1 - t
      p[#p + 1] = { u * u * ax + 2 * u * t * m[1] + t * t * ex, u * u * ay + 2 * u * t * m[2] + t * t * ey }
    end
  end
  p[#p + 1] = { c[#c][1], c[#c][2] }
  local len = 0
  p[1][3] = 0
  for i = 2, #p do len = len + dist(p[i], p[i - 1]); p[i][3] = len end
  p.len, p.phase = len, 0
  return p
end

-- "always" lines stay visible in grey when idle; the others only show when active.
local LINES = {
  { id = "solar_pump",    col = C.solar,   always = true, p = route({220,158}, {220,382}) },
  { id = "solar_battery", col = C.battery, always = true, p = route({208,157}, {208,270}, {146,270}) },
  { id = "solar_house",   col = C.house,   always = true, p = route({232,157}, {232,270}, {294,270}) },
  { id = "grid_house",    col = C.grid,    always = true, p = route({350,158}, {350,214}) },
  { id = "grid_pump",     col = C.grid,    p = route({326,153}, {326,193}, {246,193}, {246,388}) },
  { id = "grid_battery",  col = C.grid,    p = route({314,145}, {314,173}, {112,173}, {112,219}) },
  { id = "battery_house", col = C.battery, p = route({145,284}, {295,284}) },
  { id = "battery_pump",  col = C.battery, p = route({140,298}, {206,298}, {206,384}) },
  { id = "export_solar",  col = C.solar,   p = route({250,149}, {250,180}, {322,180}, {322,150}) },
  { id = "export_battery", col = C.battery, p = route({112,219}, {112,173}, {314,173}, {314,145}) },
}

local function point(p, d)
  for i = 2, #p do
    if d <= p[i][3] then
      local a, b = p[i - 1], p[i]
      local t = b[3] > a[3] and (d - a[3]) / (b[3] - a[3]) or 0
      return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
    end
  end
  return p[#p][1], p[#p][2]
end

-- Home Assistant does not say which watt went where, so this is an estimate:
-- solar is used first, then the battery, and the grid covers the rest.
local function flows()
  local function pos(v) return math.max(v or 0, 0) end
  local left = {
    solar = pos(val.solar), supply = pos(-(val.battery or 0)), import = pos(val.grid),
    house = pos(val.house), pump = pos(val.pump), charge = pos(val.battery), export = pos(-(val.grid or 0)),
  }
  local f = {}
  local function send(id, from, to)
    local w = math.min(left[from], left[to])
    f[id] = w; left[from] = left[from] - w; left[to] = left[to] - w
  end
  send("solar_house", "solar", "house")
  send("solar_pump", "solar", "pump")
  send("solar_battery", "solar", "charge")
  send("export_solar", "solar", "export")
  send("battery_house", "supply", "house")
  send("battery_pump", "supply", "pump")
  send("export_battery", "supply", "export")
  send("grid_house", "import", "house")
  send("grid_pump", "import", "pump")
  send("grid_battery", "import", "charge")
  return f
end

local function draw_line(l, w)
  local a, b = l.id:match("^(%a+)_(%a+)$")
  if a == "export" then a = "grid" end
  if not has(a) or not has(b) then return end
  local on = w >= S.min_watts
  if not on and not l.always then return end
  local p = l.p
  cairo_new_path(cr)
  for i = 1, #p do cairo_line_to(cr, p[i][1], p[i][2]) end
  cairo_set_line_width(cr, 3)
  color(on and l.col or C.idle, on and 0.38 or 0.3); cairo_stroke(cr)
  if not on then return end
  -- More power, faster dots.
  local n = math.max(1, math.floor(p.len / 60 + 0.5))
  local gap = p.len / n
  p.phase = (p.phase + (18 + 62 * math.min(w / 3000, 1)) * S.frame_seconds) % gap
  for i = 0, n - 1 do
    local d = p.phase + i * gap
    local x, y = point(p, d)
    color(l.col, math.min(1, d / 12, (p.len - d) / 12))
    cairo_new_path(cr); cairo_arc(cr, x, y, 4.5, 0, 2 * math.pi); cairo_fill(cr)
  end
end

local function circle(x, y, col, a)
  cairo_new_path(cr); cairo_arc(cr, x, y, 56, 0, 2 * math.pi)
  color(C.node); cairo_fill_preserve(cr)
  color(col, a); cairo_set_line_width(cr, 4); cairo_stroke(cr)
end

local function draw()
  -- panel
  local r = 22
  cairo_new_path(cr)
  cairo_arc(cr, 440 - r, r, r, -math.pi / 2, 0)
  cairo_arc(cr, 440 - r, 540 - r, r, 0, math.pi / 2)
  cairo_arc(cr, r, 540 - r, r, math.pi / 2, math.pi)
  cairo_arc(cr, r, r, r, math.pi, 1.5 * math.pi)
  cairo_close_path(cr); color(C.panel, S.opacity); cairo_fill(cr)

  local f = flows()
  for pass = 1, 2 do                   -- idle lines first, active ones on top
    for _, l in ipairs(LINES) do
      local w = f[l.id] or 0
      if (w >= S.min_watts) == (pass == 2) then draw_line(l, w) end
    end
  end

  local n, u
  if has("solar") then
  circle(220, 102, C.solar); icon("solar", 220, 62, C.solar)
  n, u = watts(val.solar); value(n, u, 220, 117)
  text(S.labels.solar, 220, 36, 14, C.muted, false, true)
  end

  if has("grid") then
  circle(350, 102, C.grid); icon("grid", 350, 62, C.grid)
  local g = val.grid
  n, u = watts(g and math.abs(g)); value(n, u, 350, 117)
  local way = g and (g >= S.min_watts and " import" or g <= -S.min_watts and " export") or ""
  text(S.labels.grid .. way, 350, 36, 14, C.muted, false, true)
  end

  if has("house") then
  circle(350, 270, C.house); icon("house", 350, 230, C.house)
  n, u = watts(val.house); value(n, u, 350, 285)
  text(S.labels.house, 350, 354, 14, C.muted, false, true)
  end

  if has("pump") then
  circle(220, 438, C.pump); icon("pump", 220, 398, C.pump)
  n, u = watts(val.pump); value(n, u, 220, 453)
  text(S.labels.pump, 292, 443, 14, C.muted)
  end

  -- battery: ring shows state of charge
  if has("battery") then
  circle(90, 270, C.battery, 0.28); icon("battery", 90, 230, C.battery)
  if val.soc and val.soc > 0 then
    cairo_new_path(cr)
    cairo_arc(cr, 90, 270, 56, -math.pi / 2, -math.pi / 2 + 2 * math.pi * math.min(val.soc, 100) / 100)
    cairo_set_line_width(cr, 6); cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND)
    color(C.battery); cairo_stroke(cr); cairo_set_line_cap(cr, CAIRO_LINE_CAP_BUTT)
  end
  value(val.soc and string.format("%d", math.floor(val.soc + 0.5)) or "–", "%", 90, 285)
  local b, word = val.battery, ""
  if b then word = b >= S.min_watts and " charging" or b <= -S.min_watts and " discharging" or " idle" end
  text(S.labels.battery .. word, 90, 354, 14, C.muted, false, true)
  n, u = watts(b and math.abs(b)); text(n .. " " .. u, 90, 378, 18, C.battery, true, true)
  if val.temp then
    local col = C.muted
    for _, t in ipairs(S.temp_colors) do if val.temp < t.below then col = t.color; break end end
    text(string.format("%.1f °C", val.temp), 90, 401, 15, col, true, true)
  end

  end

  if status then text(status, 220, 522, 13, C.warn, false, true) end
end

-- ---------- price and solar card ----------
local forecast = dofile(DIR .. "forecast.lua")
if F.show then forecast.init(S, F, C, OUT, make_fetch) end

-- ---------- weather and rain card ----------
local weather
if W.show then
  weather = dofile(DIR .. "weather.lua")
  weather.init(S, W, C, OUT, make_fetch, DIR, forecast.decode, forecast.epoch,
    forecast.smooth)
end

-- ---------- click areas for clicks.sh, one per card ----------
S.open_url = S.open_url or "http://homeassistant.local:8123"
do
  local f = io.open((os.getenv("XDG_RUNTIME_DIR") or DIR:sub(1, -2)) .. "/ha-energy-clicks", "w")
  if f then
    f:write((string.format("%.4f", S.scale):gsub(",", ".")), "\n")
    local y = 0
    local function card(h, gap)
      y = y + gap
      if S.open_url:find("^%S+$") then f:write(string.format("0 %d 440 %d 1 web %s\n", y, y + h, S.open_url)) end
      y = y + h
    end
    card(540, 0)
    if F.show then card(forecast.H, F.gap) end
    if W.show then card(weather.H, W.gap) end
    f:close()
  end
end

-- ---------- called by Conky on every update ----------
local frame, next_poll = 0, 0

function conky_ha_energy()
  if conky_window == nil or conky_window.width < 10 then return end
  local now = os.time()
  if now >= next_poll then os.execute(fetch_cmd); next_poll = now + S.poll_seconds end
  frame = frame + 1
  local check = frame % math.max(1, math.floor(0.5 / S.frame_seconds)) == 0
  if check then read_states() end

  local cs = cairo_xlib_surface_create(conky_window.display, conky_window.drawable,
    conky_window.visual, conky_window.width, conky_window.height)
  cr = cairo_create(cs)
  ext = ext or cairo_text_extents_t:create()
  if F.show then forecast.draw(cr, ext, 540 + F.gap, check) end
  if weather then
    weather.draw(cr, ext, 540 + (F.show and F.gap + forecast.H or 0) + W.gap, check)
  end
  cairo_scale(cr, S.scale, S.scale)
  local ok, err = pcall(draw)
  if not ok then print("ha-energy: " .. tostring(err)) end
  cairo_destroy(cr); cairo_surface_destroy(cs); cr = nil
end
