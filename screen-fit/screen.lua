-- Looks at the display and sets scale, distances and visible cards to match.
-- Called by both widgets, so they always make the same choice.
local dir = os.getenv("HOME") .. "/.config/conky/screen-fit/"

-- display number n, counted like Conky does (0 is the primary display)
local function detect(n)
  local p = io.popen("xrandr --current --listmonitors 2>/dev/null")
  if not p then return nil end
  local all = {}
  for l in p:lines() do
    local i, w, wmm, h, hmm = l:match("^%s*(%d+):%s+%S+%s+(%d+)/(%d+)x(%d+)/(%d+)")
    if i then all[tonumber(i)] = { n = tonumber(i), w = tonumber(w), h = tonumber(h),
      wmm = tonumber(wmm), hmm = tonumber(hmm) } end
  end
  p:close()
  return all[n] or all[0]
end

-- cards: optional table such as { price = F, weather = W }; hidden ones get show = false
return function(S, cards)
  local ok, conf = pcall(dofile, dir .. "screens.lua")
  if not ok or not conf.auto then return nil end
  local m = detect(S.monitor or 0)
  if not m or m.h < 300 then return nil end
  S.monitor = m.n
  local own = (conf.screens or {})[m.w .. "x" .. m.h] or {}

  local hidden = {}
  for _, name in ipairs(own.hide or {}) do
    hidden[name] = true
    if cards and cards[name] then cards[name].show = false end
  end

  -- sharpness; displays that report nonsense count as ordinary
  local dpi = m.wmm > 0 and m.w / m.wmm * 25.4 or 0
  if dpi < 50 or dpi > 400 then dpi = 110 end

  -- room for the tallest column, with some space for the panel
  local gap = math.floor(60 * m.h / 1440 + 0.5)
  local right = 540 + (hidden.price and 0 or 316) + (hidden.weather and 0 or 416)
  local left = 586 + (hidden.messages and hidden.links and 0 or 36) + (hidden.messages and 0 or 102)
    + (hidden.links and 0 or 102) + (hidden.drives and 0 or 256)  -- two drives and the trash
  local fits = (m.h * 0.955 - (own.gap_y or gap)) / math.max(right, left)
  local wanted = math.max(0.7, conf.size * dpi / 110)

  S.scale = own.scale or math.floor(math.min(wanted, fits) * 100) / 100
  S.gap_x = own.gap_x or math.floor(40 * m.h / 1440 + 0.5)
  S.gap_y = own.gap_y or gap
  return m, dpi, fits
end
