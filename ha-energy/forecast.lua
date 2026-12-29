-- Price and solar forecast card, drawn below the energy flow card.
-- Loaded by ha-energy.lua, which passes in the shared bits.
local M = { W = 440, H = 300 }

-- ---------- small JSON reader ----------
local function decode(s)
  local pos = 1
  local value
  local ESC = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" }
  local function ws() pos = s:find("%S", pos) or #s + 1 end
  local function str()
    local out, i = {}, pos + 1
    while true do
      local j = s:find('["\\]', i)
      if not j then error("bad string") end
      out[#out + 1] = s:sub(i, j - 1)
      if s:sub(j, j) == '"' then pos = j + 1; return table.concat(out) end
      local e = s:sub(j + 1, j + 1)
      if e == "u" then out[#out + 1] = "?"; i = j + 6
      else out[#out + 1] = ESC[e] or e; i = j + 2 end
    end
  end
  local function list(close, item)
    local t = {}
    pos = pos + 1; ws()
    if s:sub(pos, pos) == close then pos = pos + 1; return t end
    while true do
      item(t); ws()
      local c = s:sub(pos, pos); pos = pos + 1
      if c == close then return t end
      if c ~= "," then error("bad list") end
      ws()
    end
  end
  function value()
    ws()
    local c = s:sub(pos, pos)
    if c == "{" then
      return list("}", function(t)
        local k = str(); ws(); pos = pos + 1; t[k] = value()
      end)
    elseif c == "[" then
      local n = 0
      return list("]", function(t) n = n + 1; t[n] = value() end)
    elseif c == '"' then return str()
    end
    local w = s:match("^[%w%.%+%-]+", pos)
    if not w then error("bad value") end
    pos = pos + #w
    if w == "true" then return true elseif w == "false" or w == "null" then return nil end
    return tonumber(w)
  end
  return value()
end

-- "2026-12-22T13:00:00.000000Z" or "...+01:00" to seconds since 1970
local function epoch(iso)
  if type(iso) ~= "string" then return nil end
  local y, mo, d, h, mi, s, rest = iso:match("^(%d+)-(%d+)-(%d+)[T ](%d+):(%d+):?(%d*)(.*)$")
  if not y then return nil end
  y, mo, d, h, mi, s = tonumber(y), tonumber(mo), tonumber(d), tonumber(h), tonumber(mi), tonumber(s) or 0
  local sign, oh, om = rest:match("([%+%-])(%d%d):?(%d%d)$")
  if not sign and not rest:match("Z$") then
    return os.time({ year = y, month = mo, day = d, hour = h, min = mi, sec = s })
  end
  local yy = mo <= 2 and y - 1 or y
  local era = math.floor(yy / 400)
  local yoe = yy - era * 400
  local doy = math.floor((153 * ((mo + 9) % 12) + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  local t = (era * 146097 + doe - 719468) * 86400 + h * 3600 + mi * 60 + s
  if sign then t = t - (sign == "+" and 1 or -1) * (tonumber(oh) * 3600 + tonumber(om) * 60) end
  return t
end

-- Smooth path through points { {x, y}, ... } (monotone cubic): it passes through
-- every point and never overshoots, so rain and solar cannot dip below zero.
local function smooth(cr, p)
  local n, d, m = #p, {}, {}
  for i = 1, n - 1 do d[i] = (p[i + 1][2] - p[i][2]) / math.max(p[i + 1][1] - p[i][1], 1e-6) end
  m[1], m[n] = d[1], d[n - 1]
  for i = 2, n - 1 do
    local a, b = d[i - 1], d[i]
    m[i] = a * b <= 0 and 0 or 2 * a * b / (a + b)
  end
  cairo_new_path(cr); cairo_move_to(cr, p[1][1], p[1][2])
  for i = 1, n - 1 do
    local h = (p[i + 1][1] - p[i][1]) / 3
    cairo_curve_to(cr, p[i][1] + h, p[i][2] + m[i] * h,
      p[i + 1][1] - h, p[i + 1][2] - m[i + 1] * h, p[i + 1][1], p[i + 1][2])
  end
end

function M.init(S, F, C, OUT, make_fetch)
  local file = OUT .. "-forecast"
  local ORDER = {}
  for _, k in ipairs({ "price", "solar_today", "solar_tomorrow" }) do
    if (F.entities[k] or "") ~= "" then ORDER[#ORDER + 1] = k end
  end
  local ids = {}
  for i, k in ipairs(ORDER) do ids[i] = F.entities[k] end
  local fetch_cmd = make_fetch(file, ids)

  local prices, step = {}, 3600        -- { {time, euro}, ... }
  local sun, kwh = {}, {}              -- { {time, kW}, ... }, totals per day
  local message = "Loading forecast…"
  local next_poll, dirty, drawn_minute, cache = 0, true, nil, nil

  local function read(now)
    local f = io.open(file, "r")
    if not f then return end
    local body = f:read("*a"); f:close(); os.remove(file)
    local got, i, missing = {}, 0, nil
    for json, code in body:gmatch("(.-)\nHTTP (%d+)\n") do
      i = i + 1
      if code == "200" then
        local ok, t = pcall(decode, json)
        if ok and type(t) == "table" then got[ORDER[i]] = t end
      elseif code == "404" then missing = missing or ids[i] end
    end
    dirty = true
    if not next(got) then               -- keep the old data, try again soon
      next_poll = now + 30
      if missing then message = "Not found: " .. missing
      elseif #prices + #sun == 0 then message = "Waiting for Home Assistant" end
      return
    end
    message = missing and "Not found: " .. missing or nil

    if got.price then
      local p = {}
      for _, e in ipairs((got.price.attributes or {}).forecast or {}) do
        local t = epoch(e.start_date)
        local a = type(e.price_tax_included) == "table" and tonumber(e.price_tax_included.amount)
        if t and a then p[#p + 1] = { t, a / 10000000 } end
      end
      table.sort(p, function(a, b) return a[1] < b[1] end)
      prices, step = p, 3600
      for k = 2, #p do
        local d = p[k][1] - p[k - 1][1]
        if d > 0 and d < step then step = d end
      end
      if #p == 0 then message = message or "The price sensor has no forecast" end
    end
    if got.solar_today or got.solar_tomorrow then
      sun, kwh = {}, {}
      for _, k in ipairs({ "solar_today", "solar_tomorrow" }) do
        if got[k] then
          kwh[k] = tonumber(got[k].state)
          for _, e in ipairs((got[k].attributes or {}).detailedForecast or {}) do
            local t, v = epoch(e.period_start), tonumber(e.pv_estimate)
            if t and v then sun[#sun + 1] = { t, v } end
          end
        end
      end
      table.sort(sun, function(a, b) return a[1] < b[1] end)
      if #sun == 0 then message = message or "The solar sensor has no detailed forecast" end
    end
  end

  -- round axis top: 1, 2, 2.5, 5 x 10^n per step, at most 4 steps
  local function axis(max, least)
    max = math.max(max, least)
    local mag = 10 ^ math.floor(math.log(max / 4) / math.log(10))
    for _, m in ipairs({ 1, 2, 2.5, 5, 10 }) do
      if m * mag * 4 >= max * 0.999 then return m * mag, math.ceil(max / (m * mag) - 0.001) end
    end
  end

  local function paint(cr, ext, now)
    local function color(hex, a)
      cairo_set_source_rgba(cr, math.floor(hex / 65536) / 255,
        math.floor(hex / 256) % 256 / 255, hex % 256 / 255, a or 1)
    end
    local function text(s, x, y, size, col, bold, align)
      cairo_select_font_face(cr, S.font, CAIRO_FONT_SLANT_NORMAL,
        bold and CAIRO_FONT_WEIGHT_BOLD or CAIRO_FONT_WEIGHT_NORMAL)
      cairo_set_font_size(cr, size)
      cairo_text_extents(cr, s, ext)
      local w = ext.x_advance
      if align == "right" then x = x - w elseif align == "center" then x = x - w / 2 end
      color(col); cairo_move_to(cr, x, y); cairo_show_text(cr, s)
      return w
    end
    local function line(x0, y0, x1, y1, w)
      cairo_new_path(cr); cairo_move_to(cr, x0, y0); cairo_line_to(cr, x1, y1)
      cairo_set_line_width(cr, w); cairo_stroke(cr)
    end
    local function price_color(v)
      local c = F.price_colors[1].color
      for _, p in ipairs(F.price_colors) do if v >= p.from then c = p.color end end
      return c
    end

    local W, H, r = M.W, M.H, 22
    cairo_new_path(cr)
    cairo_arc(cr, W - r, r, r, -math.pi / 2, 0)
    cairo_arc(cr, W - r, H - r, r, 0, math.pi / 2)
    cairo_arc(cr, r, H - r, r, math.pi / 2, math.pi)
    cairo_arc(cr, r, r, r, math.pi, 1.5 * math.pi)
    cairo_close_path(cr); color(C.panel, S.opacity); cairo_fill(cr)

    -- headline numbers
    local cur
    for _, p in ipairs(prices) do
      if now >= p[1] and now < p[1] + step then cur = p[2] end
    end
    local function stat(x, label, num, unit, col)
      text(label, x, 34, 14, C.muted)
      local w = text(num, x, 62, 25, col, true)
      if unit then text(unit, x + w + 4, 62, 14, C.text) end
    end
    local function energy(v) return v and string.format("%.1f", v) or "–" end
    stat(24, F.labels.price, cur and (cur <= -0.005 and "-" or "") .. string.format("€%.2f", math.abs(cur)) or "–", nil,
      cur and price_color(cur) or C.text)
    stat(164, F.labels.today, energy(kwh.solar_today), "kWh", C.text)
    stat(300, F.labels.tomorrow, energy(kwh.solar_tomorrow), "kWh", C.text)

    -- plot area: 48 hours from midnight
    local d = os.date("*t", now)
    local t0 = os.time({ year = d.year, month = d.month, day = d.day, hour = 0 })
    local tm = os.time({ year = d.year, month = d.month, day = d.day + 1, hour = 0 })
    local t1 = os.time({ year = d.year, month = d.month, day = d.day + 2, hour = 0 })
    local L, R, T, B = 50, 398, 92, 236
    local function X(t) return L + (t - t0) / (t1 - t0) * (R - L) end

    local pmax, pmin, smax, last = 0, 0, 0, t0
    for _, p in ipairs(prices) do
      if p[1] >= t0 and p[1] < t1 then
        pmax, pmin = math.max(pmax, p[2]), math.min(pmin, p[2])
        last = math.max(last, p[1] + step)
      end
    end
    for _, p in ipairs(sun) do if p[1] >= t0 and p[1] < t1 then smax = math.max(smax, p[2]) end end
    local pstep, pn = axis(pmax, 0.2)
    local sstep, sn = axis(smax, 0.4)
    local ptop, stop = pstep * pn, sstep * sn
    local below = pmin < 0 and math.ceil(-pmin / pstep) * pstep or 0
    local zero = T + (B - T) * ptop / (ptop + below)      -- shared zero line
    local function PY(v) return zero - v / ptop * (zero - T) end
    local function SY(v) return zero - v / stop * (zero - T) end

    -- grid follows the price axis; solar gets its own numbers on the right
    for i = -math.floor(below / pstep + 0.5), pn do
      local y = PY(i * pstep)
      color(C.idle, i == 0 and 0.7 or 0.25); line(L, y, R, y, 1)
      text(string.format("%.2f", i * pstep), L - 8, y + 4, 11, C.muted, false, "right")
    end
    for i = 0, sn do
      text(string.format(sstep < 0.1 and "%.2f" or "%.1f", i * sstep), R + 8, SY(i * sstep) + 4, 11, F.solar_color)
    end
    text("€/kWh", L - 8, T - 11, 11, C.muted, false, "right")
    text("kW", R + 8, T - 11, 11, F.solar_color)

    -- price bars, finished hours dimmed
    for _, p in ipairs(prices) do
      if p[1] >= t0 and p[1] < t1 then
        local x, w = X(p[1]), X(p[1] + step) - X(p[1])
        local pad = math.min(1, w * 0.15)
        color(price_color(p[2]), p[1] + step <= now and 0.35 or 0.9)
        cairo_new_path(cr)
        cairo_rectangle(cr, x + pad, math.min(PY(p[2]), zero), w - 2 * pad, math.abs(PY(p[2]) - zero))
        cairo_fill(cr)
      end
    end
    if #prices > 0 and last <= tm then
      text(F.labels.waiting, (X(tm) + R) / 2, T + 14, 12, C.muted, false, "center")
    end

    -- solar
    cairo_save(cr)
    cairo_new_path(cr); cairo_rectangle(cr, L, T - 2, R - L, B - T + 4); cairo_clip(cr)
    local function trace()
      local pts = {}
      for i, p in ipairs(sun) do pts[i] = { X(p[1]), SY(p[2]) } end
      smooth(cr, pts)
    end
    if #sun > 1 then
      trace()
      cairo_line_to(cr, X(sun[#sun][1]), zero); cairo_line_to(cr, X(sun[1][1]), zero)
      cairo_close_path(cr); color(F.solar_color, 0.3); cairo_fill(cr)
      cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND)
      trace(); color(C.panel, 0.7); cairo_set_line_width(cr, 5); cairo_stroke(cr)
      trace(); color(F.solar_color); cairo_set_line_width(cr, 2); cairo_stroke(cr)
    end
    cairo_restore(cr)

    -- time axis
    color(C.idle, 0.8); line(X(tm), T, X(tm), B + 8, 1)
    for day = 0, 1 do
      for h = 0, 18, 6 do
        local t = os.time({ year = d.year, month = d.month, day = d.day + day, hour = h })
        text(string.format("%02d", h), X(t), B + 21, 11, C.muted, false, "center")
      end
    end
    if message then
      text(message, W / 2, H - 18, 13, C.warn, false, "center")
    else
      text(F.labels.day1, (L + X(tm)) / 2, H - 20, 13, C.muted, false, "center")
      text(F.labels.day2, (X(tm) + R) / 2, H - 20, 13, C.muted, false, "center")
    end

    -- now
    local x = X(now)
    color(F.now_color); line(x, T - 4, x, B, 2)
    cairo_new_path(cr); cairo_arc(cr, x, T - 5, 4, 0, 2 * math.pi); cairo_fill(cr)
  end

  -- The chart only changes once a minute, so it is kept as a picture in between.
  function M.draw(cr, ext, y, check)
    local now = os.time()
    if now >= next_poll then os.execute(fetch_cmd); next_poll = now + F.refresh_minutes * 60 end
    if check then read(now) end
    local minute = math.floor(now / 60)
    if dirty or minute ~= drawn_minute then
      if cache then cairo_surface_destroy(cache) end
      cache = cairo_image_surface_create(CAIRO_FORMAT_ARGB32,
        math.ceil(M.W * S.scale), math.ceil(M.H * S.scale))
      local c = cairo_create(cache)
      cairo_scale(c, S.scale, S.scale)
      local ok, err = pcall(paint, c, ext, now)
      cairo_destroy(c)
      if not ok then print("ha-energy forecast: " .. tostring(err)) end
      dirty, drawn_minute = false, minute
    end
    cairo_set_source_surface(cr, cache, 0, math.floor(y * S.scale + 0.5))
    cairo_paint(cr)
  end
end

M.decode, M.epoch, M.smooth = decode, epoch, smooth
return M
