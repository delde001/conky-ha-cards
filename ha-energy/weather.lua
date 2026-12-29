-- Weather, rain graph and daily forecast in one card.
-- Loaded by ha-energy.lua, which passes in the shared bits.
local M = { W = 440, H = 400 }

function M.init(S, W, C, OUT, make_fetch, dir, decode, epoch, smooth)
  local file = OUT .. "-weather"
  local E = W.entities
  local ids, KEYS = {}, {}
  local function want(key, id, prefix)
    if (id or "") ~= "" then ids[#ids + 1] = (prefix or "") .. id; KEYS[#KEYS + 1] = key end
  end
  want("weather", E.weather); want("daily", E.weather, "daily:"); want("sun", E.sun)
  want("buienalarm", E.buienalarm); want("buienradar", E.buienradar)
  local fetch_cmd = make_fetch(file, ids)

  local now_w, days, sun, rain = nil, {}, nil, { buienalarm = {}, buienradar = {} }
  local message = "Loading weather…"
  local next_poll, dirty, drawn_minute, cache = 0, true, nil, nil

  -- ---------- data ----------
  local function when(v)
    if type(v) == "number" then return v > 1e11 and v / 1000 or v end
    return epoch(v)
  end

  local function series(list, tkey, vkey)
    local out = {}
    for _, e in ipairs(type(list) == "table" and list or {}) do
      local t, v = when(e[tkey]), tonumber(e[vkey])
      if t and v then out[#out + 1] = { t, v } end
    end
    table.sort(out, function(a, b) return a[1] < b[1] end)
    return out
  end

  local function read(now)
    local f = io.open(file, "r")
    if not f then return end
    local body = f:read("*a"); f:close(); os.remove(file)
    local got, i, missing = {}, 0, nil
    for json, code in body:gmatch("(.-)\nHTTP (%d+)\n") do
      i = i + 1
      if code == "200" then
        local ok, t = pcall(decode, json)
        if ok and type(t) == "table" then got[KEYS[i]] = t end
      elseif code == "404" then missing = missing or ids[i] end
    end
    dirty = true
    if not next(got) then               -- keep the old data, try again soon
      next_poll = now + 30
      if missing then message = "Not found: " .. missing
      elseif not now_w then message = "Waiting for Home Assistant" end
      return
    end
    message = missing and "Not found: " .. missing or nil

    if got.weather then
      now_w = got.weather.attributes or {}
      now_w.condition = got.weather.state
    end
    if got.sun then sun = got.sun.attributes end
    local list = got.daily and ((got.daily.service_response or {})[E.weather] or {}).forecast
      or got.weather and (got.weather.attributes or {}).forecast   -- older Home Assistant
    if list then
      local d = os.date("*t", now)
      local t0 = os.time({ year = d.year, month = d.month, day = d.day, hour = 0 })
      days = {}
      for _, e in ipairs(list) do
        local t = when(e.datetime)
        if t and t >= t0 and #days < 6 then e.t = t; days[#days + 1] = e end
      end
    end
    if #days == 0 then message = message or "No daily forecast from " .. E.weather end
    if got.buienalarm then
      rain.buienalarm = series((got.buienalarm.attributes or {}).data, "time", "precipitationrate")
    end
    if got.buienradar then
      local data = (got.buienradar.attributes or {}).data
      rain.buienradar = series(type(data) == "table" and data.forecasts, "dateTime", "dataValue")
    end
  end

  local function at(s, t)               -- value between two samples, nil outside the data
    for i = 2, #s do
      if t >= s[i - 1][1] and t <= s[i][1] then
        local a, b = s[i - 1], s[i]
        return b[1] == a[1] and b[2] or a[2] + (b[2] - a[2]) * (t - a[1]) / (b[1] - a[1])
      end
    end
    -- some sources start at the next full hour: use the first value until then
    if s[1] and t < s[1][1] and s[1][1] - t <= 3600 then return s[1][2] end
  end

  -- One sentence about the next 24 hours; the wetter of the two sources counts.
  local function outlook(now)
    local first, stop, last
    for t = now, now + 86400, 600 do
      local a, b = at(rain.buienalarm, t), at(rain.buienradar, t)
      if a or b then
        last = t
        if math.max(a or 0, b or 0) >= W.rain_from then first = first or t
        elseif first and not stop then stop = t end
      end
    end
    if not last then return W.labels.no_rain_data, false end
    local hours = math.floor((last - now) / 3600 + 0.5)
    local function clock(t) return os.date("%H:%M", math.floor(t / 600 + 0.5) * 600) end
    if not first then return W.labels.dry:format(hours), false end
    if first == now then
      if stop then return W.labels.raining:format(clock(stop)), true end
      return W.labels.raining_on:format(hours), true
    end
    return W.labels.rain_from:format(clock(first)), true
  end

  -- ---------- icons ----------
  local ICON = dofile(dir .. "weather-icons.lua")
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
  local TINT = {
    sunny = 0xF5B942, ["clear-night"] = 0xC9D3FF, partlycloudy = 0xF0D9A0,
    rainy = 0x6FBEF5, pouring = 0x4AA8F0, ["snowy-rainy"] = 0xA9D8F5, snowy = 0xEAF4FB, hail = 0xBFE3F5,
    lightning = 0xFFD54A, ["lightning-rainy"] = 0xFFD54A, exceptional = C.warn,
  }

  -- ---------- drawing ----------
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
    -- icon of `size` px centred on x, y; optionally turned
    local function icon(name, x, y, size, col, degrees)
      cairo_save(cr); cairo_translate(cr, x, y)
      if degrees then cairo_rotate(cr, math.rad(degrees)) end
      cairo_scale(cr, size / 24, size / 24); cairo_translate(cr, -12, -12)
      cairo_new_path(cr)
      for _, o in ipairs(ICON[name] or ICON.exceptional) do
        if o[1] == "M" then cairo_move_to(cr, o[2], o[3])
        elseif o[1] == "L" then cairo_line_to(cr, o[2], o[3])
        elseif o[1] == "C" then cairo_curve_to(cr, o[2], o[3], o[4], o[5], o[6], o[7])
        else cairo_close_path(cr) end
      end
      color(col); cairo_fill(cr); cairo_restore(cr)
    end
    local function cond(name, x, y, size) icon(name, x, y, size, TINT[name] or 0xC5D0DA) end
    local function num(v, f) v = tonumber(v); return v and (f:format(v):gsub("^%-(0%.?0*)$", "%1")) end

    local headline, wet = outlook(now)
    local graph = wet or (not W.hide_dry_graph and #rain.buienalarm + #rain.buienradar > 0)
    local cut = graph and 0 or 94                   -- the card shrinks when it stays dry
    local H, r = M.H - cut, 22

    cairo_new_path(cr)
    cairo_arc(cr, M.W - r, r, r, -math.pi / 2, 0)
    cairo_arc(cr, M.W - r, H - r, r, 0, math.pi / 2)
    cairo_arc(cr, r, H - r, r, math.pi / 2, math.pi)
    cairo_arc(cr, r, r, r, math.pi, 1.5 * math.pi)
    cairo_close_path(cr); color(C.panel, S.opacity); cairo_fill(cr)

    -- current conditions
    local w = now_w
    if w then
      cond(w.condition, 50, 48, 54)
      text((num(w.temperature, "%.1f") or "–") .. "°", 88, 50, 32, C.text, true)
      text(W.conditions[w.condition] or tostring(w.condition), 88, 73, 14, C.muted)

      local function fact(name, x, y, s, deg)
        if not s then return end
        icon(name, x + 8, y - 5, 17, C.muted, deg)
        text(s, x + 23, y, 13, C.text)
      end
      local b = tonumber(w.wind_bearing)
      local dirname = b and W.compass[math.floor(b / 45 + 0.5) % 8 + 1] or
        (type(w.wind_bearing) == "string" and w.wind_bearing) or ""
      local wind = num(w.wind_speed, "%.0f")
      -- the arrow points where the wind is blowing to
      fact(b and "arrow" or "wind", 222, 34, wind and (dirname .. " " .. wind .. " " .. (w.wind_speed_unit or "")), b and b + 180)
      local hum, pre = num(w.humidity, "%.0f"), num(w.pressure, "%.0f")
      fact("humidity", 222, 56, hum and hum .. " %")
      fact("pressure", 222, 78, pre and pre .. " " .. (w.pressure_unit or ""))
      local up, down = sun and when(sun.next_rising), sun and when(sun.next_setting)
      fact("sunrise", 346, 34, up and os.date("%H:%M", math.floor(up)))
      fact("sunset", 346, 56, down and os.date("%H:%M", math.floor(down)))
      local feels = num(w.apparent_temperature, "%.0f")
      fact("feels", 346, 78, feels and W.labels.feels .. " " .. feels .. "°")
    end

    -- rain
    text(headline, 24, 116, 14, wet and C.text or C.muted, true)
    if graph then
      local L, R, T, B = 50, 416, 130, 190
      local span = 86400
      local function X(t) return L + (t - now) / span * (R - L) end
      local lw = text("Buienradar", R, 116, 11, W.buienradar_color, false, "right")
      text("Buienalarm", R - lw - 10, 116, 11, W.buienalarm_color, false, "right")

      local max = 0
      for _, s in pairs(rain) do
        for _, p in ipairs(s) do if p[1] >= now - 3600 and p[1] <= now + span then max = math.max(max, p[2]) end end
      end
      local top = math.floor(max * 2 + 0.5) / 2 + 0.5
      local function Y(v) return B - v / top * (B - T) end

      color(C.idle, 0.7); line(L, B, R, B, 1)
      text("0", L - 8, B + 4, 11, C.muted, false, "right")
      text(("%.1f"):format(top), L - 8, T + 8, 11, C.muted, false, "right")
      text("mm/h", L - 8, (T + B) / 2 + 6, 11, C.muted, false, "right")

      cairo_save(cr)
      cairo_new_path(cr); cairo_rectangle(cr, L, T - 2, R - L, B - T + 3); cairo_clip(cr)
      cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND)
      for _, k in ipairs({ "buienradar", "buienalarm" }) do
        local s, col = rain[k], W[k .. "_color"]
        if #s > 1 then
          local function trace()
            local pts = {}
            if s[1][1] > now then pts[1] = { X(now), Y(s[1][2]) } end
            for _, p in ipairs(s) do pts[#pts + 1] = { X(p[1]), Y(p[2]) } end
            smooth(cr, pts)
          end
          trace()
          cairo_line_to(cr, X(s[#s][1]), B); cairo_line_to(cr, X(math.min(now, s[1][1])), B)
          cairo_close_path(cr); color(col, 0.22); cairo_fill(cr)
          trace(); color(col); cairo_set_line_width(cr, 2); cairo_stroke(cr)
        end
      end
      cairo_restore(cr)

      -- level lines, skipping names that would touch each other
      local free = B - 4
      for _, l in ipairs(W.levels) do
        if l.at < top then
          local y = Y(l.at)
          color(C.muted, 0.35); line(L, y, R, y, 1)
          if y <= free and y - 3 > T + 7 then
            text(l.name, R - 3, y - 3, 10, C.muted, false, "right"); free = y - 12
          end
        end
      end
      local d = os.date("*t", now)
      for h = 0, 48, 3 do
        local t = os.time({ year = d.year, month = d.month, day = d.day, hour = h })
        local x = X(t)
        if x >= L + 4 and x <= R - 4 then
          color(C.idle, h % 24 == 0 and 0.8 or 0.25); line(x, T, x, B + 3, 1)
          text(os.date("%H", t), x, B + 16, 11, C.muted, false, "center")
        end
      end
    end

    -- days: icon, high and low on one shared temperature scale, rain, wind
    local y0 = 226 - cut
    color(C.idle, 0.35); line(24, y0, 416, y0, 1)
    local hi, lo = -math.huge, math.huge
    for _, e in ipairs(days) do
      local a, b = tonumber(e.temperature), tonumber(e.templow) or tonumber(e.temperature)
      if a then hi, lo = math.max(hi, a, b), math.min(lo, a, b) end
    end
    local range = math.max(hi - lo, 4)
    local function TY(v) return y0 + 78 + (hi - v) / range * 30 end
    for i, e in ipairs(days) do
      local x = 24 + (i - 0.5) * 392 / 6
      local d = os.date("*t", math.floor(e.t))
      local same = os.date("%j", math.floor(e.t)) == os.date("%j", now)
      text(same and W.labels.today or W.days[d.wday], x, y0 + 20, 13, same and C.text or C.muted, same, "center")
      cond(e.condition, x, y0 + 40, 26)
      local a, b = tonumber(e.temperature), tonumber(e.templow)
      if a then
        local ya, yb = TY(a), TY(b or a)
        cairo_new_path(cr); cairo_move_to(cr, x, ya); cairo_line_to(cr, x, yb + 0.01)
        cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND); cairo_set_line_width(cr, 6)
        local g = cairo_pattern_create_linear(0, TY(hi), 0, TY(hi - range))
        cairo_pattern_add_color_stop_rgb(g, 0, 0.96, 0.73, 0.26)
        cairo_pattern_add_color_stop_rgb(g, 1, 0.44, 0.69, 1)
        cairo_set_source(cr, g); cairo_stroke(cr); cairo_pattern_destroy(g)
        cairo_set_line_cap(cr, CAIRO_LINE_CAP_BUTT)
        text(num(a, "%.0f") .. "°", x + 2, ya - 7, 14, C.text, true, "center")
        if b then text(num(b, "%.0f") .. "°", x + 2, yb + 17, 13, C.muted, false, "center") end
      end
      local mm = tonumber(e.precipitation)
      local chance = tonumber(e.precipitation_probability)
      local s = mm and (mm >= 0.05 and ("%.1f mm"):format(mm) or "–") or chance and ("%d %%"):format(chance) or ""
      text(s, x, y0 + 142, 12, (mm or chance or 0) >= 0.05 and 0x6FBEF5 or C.muted, false, "center")
      local ws, wb = num(e.wind_speed, "%.0f"), tonumber(e.wind_bearing)
      if ws then
        if wb then icon("arrow", x - 11, y0 + 155, 12, C.muted, wb + 180) end
        text(ws, x + (wb and 6 or 0), y0 + 159, 12, C.muted, false, "center")
      end
    end
    if message then text(message, 220, #days == 0 and y0 + 80 or 92, 12, C.warn, false, "center") end
  end

  -- Redrawn once a minute, kept as a picture in between.
  function M.draw(cr, ext, y, check)
    local now = os.time()
    if now >= next_poll then os.execute(fetch_cmd); next_poll = now + W.refresh_minutes * 60 end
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
      if not ok then print("ha-energy weather: " .. tostring(err)) end
      dirty, drawn_minute = false, minute
    end
    cairo_set_source_surface(cr, cache, 0, math.floor(y * S.scale + 0.5))
    cairo_paint(cr)
  end
end

return M
