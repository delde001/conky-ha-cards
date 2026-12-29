-- Clock, music and computer cards for Conky (Lua + Cairo)
require "cairo"
pcall(require, "cairo_xlib")   -- separate module since Conky 1.20

local DIR = os.getenv("HOME") .. "/.config/conky/desktop-card/"
local S = dofile(DIR .. "settings.lua")
local MS = dofile(DIR .. "messages-settings.lua")
local LS = dofile(DIR .. "links-settings.lua")
local DS = dofile(DIR .. "drives-settings.lua")
local fitted_ok, fit = pcall(dofile, os.getenv("HOME") .. "/.config/conky/screen-fit/screen.lua")
if fitted_ok then fit(S, { drives = DS, messages = MS, links = LS }) end   -- size for this display
local K, L = S.colors, S.labels
local C = { panel = 0x0D141B, node = 0x131D26, text = 0xF1F5F8, muted = 0xB4C1CD, idle = 0x5B6B79 }

-- ---------- small helpers ----------
local function slurp(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("*a"); f:close()
  return s
end
local function lines_of(cmd)
  local t, p = {}, io.popen(cmd .. " 2>/dev/null")
  if p then for l in p:lines() do t[#t + 1] = l end; p:close() end
  return t
end
local function quote(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

-- ---------- computer ----------
local pc = { cpu = 0, down = 0, up = 0 }
local down_hist, up_hist = {}, {}
for i = 1, S.history_seconds do down_hist[i], up_hist[i] = 0, 0 end

-- processor temperature sensor, looked up once
local temp_file
for _, f in ipairs(lines_of("ls -d /sys/class/hwmon/hwmon*")) do
  local name = (slurp(f .. "/name") or ""):gsub("%s", "")
  if ({ coretemp = 1, k10temp = 1, zenpower = 1, cpu_thermal = 1 })[name] and slurp(f .. "/temp1_input") then
    temp_file = f .. "/temp1_input"; break
  end
end
if not temp_file then
  for _, f in ipairs(lines_of("ls -d /sys/class/thermal/thermal_zone*")) do
    if (slurp(f .. "/type") or ""):find("^x86_pkg_temp") then temp_file = f .. "/temp"; break end
  end
end

-- the connection that carries the default route
local function active_network()
  if S.network ~= "" then return S.network end
  local best, metric
  for l in (slurp("/proc/net/route") or ""):gmatch("[^\n]+") do
    local dev, dest, m = l:match("^(%S+)%s+(%x+)%s+%x+%s+%x+%s+%d+%s+%d+%s+(%d+)")
    if dest == "00000000" and (not metric or tonumber(m) < metric) then best, metric = dev, tonumber(m) end
  end
  return best
end

local last = {}
local function uptime() return tonumber((slurp("/proc/uptime") or ""):match("^[%d%.]+")) or 0 end

local function measure()
  local up = uptime()
  local dt = last.up and up - last.up or 0
  last.up = up
  pc.uptime = up

  local n, sum = {}, 0
  for v in ((slurp("/proc/stat") or ""):match("^cpu%s+([^\n]+)") or ""):gmatch("%d+") do
    n[#n + 1] = tonumber(v)
  end
  for i = 1, math.min(8, #n) do sum = sum + n[i] end
  local idle = (n[4] or 0) + (n[5] or 0)
  if last.sum and sum > last.sum then
    local now = 100 * (1 - (idle - last.idle) / (sum - last.sum))
    pc.cpu = last.cpu and (last.cpu + now) / 2 or now      -- average of two readings
    last.cpu = now
  end
  last.sum, last.idle = sum, idle

  local mi = slurp("/proc/meminfo") or ""
  local total = tonumber(mi:match("MemTotal:%s*(%d+)"))
  local free = tonumber(mi:match("MemAvailable:%s*(%d+)"))
  if total and free then pc.mem_total, pc.mem_used = total / 1048576, (total - free) / 1048576 end

  local t = temp_file and tonumber(slurp(temp_file))
  pc.temp = t and t / 1000

  local dev = active_network()
  local base = dev and "/sys/class/net/" .. dev .. "/statistics/"
  local rx = base and tonumber(slurp(base .. "rx_bytes"))
  local tx = base and tonumber(slurp(base .. "tx_bytes"))
  if rx and tx and last.dev == dev and dt > 0 then
    pc.down, pc.up = math.max(0, rx - last.rx) / dt, math.max(0, tx - last.tx) / dt
  else pc.down, pc.up = 0, 0 end
  pc.online = rx ~= nil
  last.dev, last.rx, last.tx = dev, rx, tx
  table.remove(down_hist, 1); down_hist[#down_hist + 1] = pc.down
  table.remove(up_hist, 1); up_hist[#up_hist + 1] = pc.up

  -- disk and busiest program come from Conky itself
  pc.disk = tonumber(conky_parse("${fs_used_perc " .. S.disk .. "}"))
  local function size(s) return (s:gsub("%s", ""):gsub("([KMGT])iB", " %1B"):gsub("K", "k")) end
  pc.disk_used = size(conky_parse("${fs_used " .. S.disk .. "}"))
  pc.disk_size = size(conky_parse("${fs_size " .. S.disk .. "}"))
  pc.top = conky_parse("${top name 1}"):gsub("^%s+", ""):gsub("%s+$", "")
  pc.top_cpu = tonumber((conky_parse("${top cpu 1}"):gsub("%s", "")))
end

local function rate(v)
  if v >= 999500 then return string.format("%.1f", v / 1e6), "MB/s" end
  return string.format("%.0f", v / 1000), "kB/s"
end

local function up_text(s)
  local m = math.floor(s / 60)
  local d, h = math.floor(m / 1440), math.floor(m / 60) % 24
  if d > 0 then return string.format("%s %d %s %d %s", L.up, d, L.day, h, L.hour) end
  if h > 0 then return string.format("%s %d %s %d %s", L.up, h, L.hour, m % 60, L.minute) end
  return string.format("%s %d %s", L.up, m, L.minute)
end

-- ---------- music ----------
local SEP = "\31"
local FORMAT = table.concat({ "{{status}}", "{{playerInstance}}", "{{position}}",
  "{{mpris:length}}", "{{title}}", "{{artist}}" }, SEP)

local function read_player()
  if not S.show_player then return nil end
  local who = S.player ~= "" and "-p " .. quote(S.player) or "-a"
  local best
  for _, l in ipairs(lines_of("timeout 1 playerctl " .. who .. " metadata --format " .. quote(FORMAT))) do
    local f = {}
    for v in (l .. SEP):gmatch("(.-)" .. SEP) do f[#f + 1] = v end
    if #f >= 6 and f[1] ~= "Stopped" and f[5] ~= "" then
      local t = { status = f[1], name = f[2], pos = (tonumber(f[3]) or 0) / 1e6,
        len = (tonumber(f[4]) or 0) / 1e6, title = f[5], artist = f[6] }
      if not best or (t.status == "Playing" and best.status ~= "Playing") then best = t end
    end
  end
  return best
end

local function clock_time(s)
  s = math.max(0, math.floor(s))
  if s >= 3600 then return string.format("%d:%02d:%02d", s // 3600, s // 60 % 60, s % 60) end
  return string.format("%02d:%02d", s // 60, s % 60)
end

-- ---------- click areas for clicks.sh ----------
local RUN = (os.getenv("XDG_RUNTIME_DIR") or DIR:sub(1, -2)) .. "/desktop-card"
local click, origin = {}, 0               -- lines: x0 y0 x1 y1 button action argument
local function area(x0, y0, x1, y1, button, action, arg)
  if arg and not arg:find("^[%w%._%-:@/#%?=&%%%+~,]+$") then return end
  click[#click + 1] = string.format("%d %d %d %d %d %s %s", x0, y0 + origin, x1, y1 + origin, button, action, arg or "-")
end
local function write_clicks()
  local f = io.open(RUN .. "/clicks.new", "w")
  if not f then return end
  f:write((string.format("%.4f", S.scale):gsub(",", ".")), "\n", table.concat(click, "\n"), "\n"); f:close()
  os.rename(RUN .. "/clicks.new", RUN .. "/clicks")   -- in one go, never half a file
end

-- ---------- drawing ----------
local cr, ext

local function color(hex, a)
  cairo_set_source_rgba(cr, math.floor(hex / 65536) / 255,
    math.floor(hex / 256) % 256 / 255, hex % 256 / 255, a or 1)
end

local function font(size, bold, family)
  cairo_select_font_face(cr, family or S.font, CAIRO_FONT_SLANT_NORMAL,
    bold and CAIRO_FONT_WEIGHT_BOLD or CAIRO_FONT_WEIGHT_NORMAL)
  cairo_set_font_size(cr, size)
end

local function width(s) cairo_text_extents(cr, s, ext); return ext.x_advance end

local function text(s, x, y, size, col, bold, align, family)
  font(size, bold, family)
  local w = width(s)
  if align == "right" then x = x - w elseif align == "center" then x = x - w / 2 end
  color(col); cairo_move_to(cr, x, y); cairo_show_text(cr, s)
  return w
end

-- one line, shortened with "…" if it is too wide
local function fitted(s, x, y, size, col, bold, max)
  local family = s:find("[\208-\244]") and S.cjk_font or S.font
  font(size, bold, family)
  if width(s) > max then
    repeat s = s:gsub("[%z\1-\127\194-\244][\128-\191]*$", "") until s == "" or width(s .. "…") <= max
    s = s:gsub("%s+$", "") .. "…"
  end
  text(s, x, y, size, col, bold, nil, family)
end

local ICON = dofile(DIR .. "icons.lua")
for name, d in pairs(ICON) do
  local ops, x, y = {}, 0, 0
  for cmd, args in d:gmatch("(%a)([^%a]*)") do
    local n = {}
    for v in args:gmatch("%-?%d*%.?%d+") do n[#n + 1] = tonumber(v) end
    local size = ({ M = 2, L = 2, H = 1, V = 1, C = 6, Q = 4, Z = 0 })[cmd]
    if size == 0 then ops[#ops + 1] = { "Z" } end
    for i = 1, size > 0 and #n or 0, size > 0 and size or 1 do
      if cmd == "H" then x = n[i]; ops[#ops + 1] = { "L", x, y }
      elseif cmd == "V" then y = n[i]; ops[#ops + 1] = { "L", x, y }
      elseif cmd == "C" then
        ops[#ops + 1] = { "C", n[i], n[i+1], n[i+2], n[i+3], n[i+4], n[i+5] }; x, y = n[i+4], n[i+5]
      elseif cmd == "Q" then
        local qx, qy, ex, ey = n[i], n[i+1], n[i+2], n[i+3]
        ops[#ops + 1] = { "C", x + (qx-x)*2/3, y + (qy-y)*2/3, ex + (qx-ex)*2/3, ey + (qy-ey)*2/3, ex, ey }
        x, y = ex, ey
      else x, y = n[i], n[i+1]; ops[#ops + 1] = { (cmd == "M" and i == 1) and "M" or "L", x, y } end
    end
  end
  ICON[name] = ops
end

local function icon(name, x, y, size, col)
  name = ICON[name] and name or "link"
  cairo_save(cr); cairo_translate(cr, x - size / 2, y - size / 2)
  cairo_scale(cr, size / 24, size / 24); cairo_new_path(cr)
  for _, o in ipairs(ICON[name]) do
    if o[1] == "M" then cairo_move_to(cr, o[2], o[3])
    elseif o[1] == "L" then cairo_line_to(cr, o[2], o[3])
    elseif o[1] == "C" then cairo_curve_to(cr, o[2], o[3], o[4], o[5], o[6], o[7])
    else cairo_close_path(cr) end
  end
  color(col); cairo_fill(cr); cairo_restore(cr)
end

local function panel(h)
  local r = 22
  cairo_new_path(cr)
  cairo_arc(cr, 440 - r, r, r, -math.pi / 2, 0)
  cairo_arc(cr, 440 - r, h - r, r, 0, math.pi / 2)
  cairo_arc(cr, r, h - r, r, math.pi / 2, math.pi)
  cairo_arc(cr, r, r, r, math.pi, 1.5 * math.pi)
  cairo_close_path(cr); color(C.panel, S.opacity); cairo_fill(cr)
end

local function rule(y, a)
  color(C.idle, a or 0.35); cairo_set_line_width(cr, 1)
  cairo_new_path(cr); cairo_move_to(cr, 24, y); cairo_line_to(cr, 416, y); cairo_stroke(cr)
end

local function ring(x, y, r, part, col)
  cairo_new_path(cr); cairo_arc(cr, x, y, r, 0, 2 * math.pi)
  color(C.node); cairo_fill_preserve(cr)
  color(col, 0.3); cairo_set_line_width(cr, 4); cairo_stroke(cr)
  if part and part > 0 then
    cairo_new_path(cr)
    cairo_arc(cr, x, y, r, -math.pi / 2, -math.pi / 2 + 2 * math.pi * math.min(part, 1))
    cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND); cairo_set_line_width(cr, 6)
    color(col); cairo_stroke(cr); cairo_set_line_cap(cr, CAIRO_LINE_CAP_BUTT)
  end
end

-- number with a smaller unit behind it
local function value(num, unit, x, y, size, centered)
  font(size, true); local w1 = width(num)
  font(14, false); local w2 = width(unit)
  if centered then x = x - (w1 + 4 + w2) / 2 end
  text(num, x, y, size, C.text, true); text(unit, x + w1 + 4, y, 14, C.text)
end

-- smooth area through the history, dir = 1 up or -1 down
local function wave(h, base, height, top, col, dir)
  local n = #h
  local function X(i) return 24 + 392 * (i - 1) / (n - 1) end
  local function Y(i) return base - dir * height * math.min(h[i] / top, 1) end
  local function trace()
    cairo_new_path(cr); cairo_move_to(cr, X(1), Y(1))
    for i = 1, n - 1 do
      local m = (X(i) + X(i + 1)) / 2
      cairo_curve_to(cr, m, Y(i), m, Y(i + 1), X(i + 1), Y(i + 1))
    end
  end
  trace(); cairo_line_to(cr, 416, base); cairo_line_to(cr, 24, base); cairo_close_path(cr)
  color(col, 0.25); cairo_fill(cr)
  trace(); color(col); cairo_set_line_width(cr, 2)
  cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND); cairo_stroke(cr)
end

local ROW = 161      -- height of the music row inside the clock card

local function draw_clock(p)
  panel(p and 210 or 112)
  local d = os.date("*t")
  text(os.date(S.time_format), 22, 80, S.time_size or 62, C.text, true)
  text(S.days[d.wday], 416, 54, 26, K.day, true, "right")
  text(d.day .. " " .. S.months[d.month], 416, 80, 16, C.text, false, "right")
  if not p then return end
  rule(112)
  ring(56, ROW, 30, p.len > 0 and p.pos / p.len or 0, K.player)
  icon(p.status == "Playing" and "pause" or "play", 56, ROW, 30, C.text)
  fitted(p.title, 104, ROW - 14, 16, C.text, true, 312)
  if p.artist ~= "" then fitted(p.artist, 104, ROW + 6, 14, C.muted, false, 222) end
  text(clock_time(p.pos) .. (p.len > 0 and " / " .. clock_time(p.len) or ""),
    104, ROW + (p.artist ~= "" and 26 or 8), 13, C.muted)
  icon("previous", 354, ROW + 13, 30, C.text)
  icon("next", 400, ROW + 13, 30, C.text)
  area(24, ROW - 34, 88, ROW + 34, 1, "play-pause", p.name)
  area(331, ROW - 8, 376, ROW + 38, 1, "previous", p.name)
  area(377, ROW - 8, 423, ROW + 38, 1, "next", p.name)
end

local function draw_computer()
  panel(360)
  area(0, 0, 440, 360, 1, "monitor")
  local function gauge(x, key, percent, detail)
    text(L[key], x, 30, 14, C.muted, false, "center")
    ring(x, 96, 56, (percent or 0) / 100, K[key])
    icon(key, x, 69, 27, K[key])
    value(percent and string.format("%.0f", percent) or "–", "%", x, 111, 25, true)
    if detail then text(detail, x, 175, 13, C.muted, false, "center") end
  end
  gauge(80, "cpu", pc.cpu, pc.temp and string.format("%.0f °C", pc.temp))
  gauge(220, "memory", pc.mem_total and 100 * pc.mem_used / pc.mem_total,
    pc.mem_total and string.format("%.1f %s %.0f GB", pc.mem_used, L.of, pc.mem_total))
  local used = pc.disk_used
  local unit = pc.disk_size and pc.disk_size:match("%a+$")
  if used and unit and used:match("%a+$") == unit then used = used:gsub("%s*%a+$", "") end
  gauge(360, "disk", pc.disk, used and used .. " " .. L.of .. " " .. pc.disk_size)

  rule(196)
  icon("down", 32, 219, 18, K.down); icon("up", 232, 219, 18, K.upload)
  local n, u = rate(pc.down); value(pc.online and n or "–", u, 46, 225, 18)
  n, u = rate(pc.up); value(pc.online and n or "–", u, 246, 225, 18)
  local top = 100000                    -- quiet traffic stays low in the graph
  for i = 1, #down_hist do top = math.max(top, down_hist[i], up_hist[i]) end
  wave(down_hist, 278, 34, top, K.down, 1)
  wave(up_hist, 280, 34, top, K.upload, -1)
  rule(279, 0.7)

  icon("uptime", 32, 335, 17, C.muted)
  text(up_text(pc.uptime or 0), 46, 340, 13, C.text)
  if pc.top and pc.top ~= "" and pc.top_cpu then
    text(string.format("%s %s %.1f %%", L.busiest, pc.top, pc.top_cpu), 416, 340, 13, C.muted, false, "right")
  end
end

-- ---------- messages ----------
local messages = (MS.show or LS.show) and dofile(DIR .. "messages.lua")(MS, LS, RUN, DIR, {
  C = C, color = color, text = text, icon = icon, ring = ring, panel = panel, area = area })

-- ---------- drives and trash ----------
local drives = DS.show and dofile(DIR .. "drives.lua")(DS, RUN, {
  C = C, color = color, text = text, fitted = fitted, icon = icon, ring = ring, panel = panel, area = area })

-- ---------- called by Conky every second ----------
function conky_desktop_card()
  if conky_window == nil or conky_window.width < 10 then return end
  measure()
  local p = read_player()
  if messages then messages.update() end
  if drives then drives.update() end

  local cs = cairo_xlib_surface_create(conky_window.display, conky_window.drawable,
    conky_window.visual, conky_window.width, conky_window.height)
  cr = cairo_create(cs)
  ext = ext or cairo_text_extents_t:create()
  cairo_scale(cr, S.scale, S.scale)
  click = {}

  -- the cards are stacked without holes, whatever their height is right now
  local clock_h, drives_h = p and 210 or 112, drives and drives.height() or 0
  local messages_h = messages and messages.height() or 0
  local total = clock_h + 16 + 360 + (messages_h > 0 and 16 + messages_h or 0) + (drives_h > 0 and 16 + drives_h or 0)
  origin = S.alignment:find("^bottom") and math.floor(conky_window.height / S.scale) - total or 0
  local function card(h, draw, arg)
    cairo_save(cr); cairo_translate(cr, 0, origin)
    local ok, err = pcall(draw, arg)
    if not ok then print("desktop-card: " .. tostring(err)) end
    cairo_restore(cr); origin = origin + h + 16
  end
  card(clock_h, draw_clock, p)
  card(360, draw_computer)
  if messages_h > 0 then card(messages_h, messages.draw, cr) end
  if drives_h > 0 then card(drives_h, drives.draw, cr) end

  write_clicks()
  cairo_destroy(cr); cairo_surface_destroy(cs); cr = nil
end
