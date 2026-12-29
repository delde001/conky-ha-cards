-- Messages and links card. Loaded by desktop-card.lua, which passes in the drawing tools.
return function(S, LS, RUN, DIR, G)
local M = {}
local C = G.C
local count, problem, next_poll = {}, {}, 0
local file = RUN .. "/mail"

local function word(s) return (tostring(s):gsub("[^%w%.@%-]", "")) end   -- safe inside a command
local fetch = string.format("'%s/mail.sh' '%s' %d %s %s %s >/dev/null 2>&1 &",
  DIR:gsub("/$", ""):gsub("'", "'\\''"), file:gsub("'", "'\\''"), S.max_age_days,
  S.gmail_primary_only and "primary" or "all", word(S.marktplaats_from), word(S.tweakers_from))

function M.update()
  if not S.show then return end
  local now = os.time()
  if now >= next_poll then os.execute(fetch); next_poll = now + S.refresh_minutes * 60 end
  local f = io.open(file, "r")
  if not f then return end
  count, problem = {}, {}
  for l in f:lines() do
    local id, v = l:match("^(%a+) (%w+)$")
    if id then
      if tonumber(v) then count[id] = (count[id] or 0) + tonumber(v) else problem[id] = v end
    end
  end
  f:close()
end

local rows = {}
if S.show and #S.pages > 0 then rows[#rows + 1] = S.pages end
if LS.show and #LS.pages > 0 then rows[#rows + 1] = LS.pages end

function M.height() return #rows > 0 and 20 + 102 * #rows or 0 end

-- a picture, centred on x, y and at most `size` high or wide
local pictures = {}
local function picture(cr, path, x, y, size)
  if path:sub(1, 1) ~= "/" then path = DIR .. path end
  if pictures[path] == nil then
    local f = io.open(path, "rb")
    local png = f and f:read(8) == "\137PNG\r\n\26\n"
    if f then f:close() end
    local s = png and cairo_image_surface_create_from_png(path)
    pictures[path] = s and cairo_surface_status(s) == 0 and s or false
  end
  local s = pictures[path]
  if not s then return false end
  local w, h = cairo_image_surface_get_width(s), cairo_image_surface_get_height(s)
  local k = size / math.max(w, h)
  cairo_save(cr)
  cairo_translate(cr, x - w * k / 2, y - h * k / 2); cairo_scale(cr, k, k)
  cairo_set_source_surface(cr, s, 0, 0)
  cairo_pattern_set_filter(cairo_get_source(cr), CAIRO_FILTER_GOOD)
  cairo_paint(cr); cairo_restore(cr)
  return true
end

local function draw_row(cr, pages, top)
  local w = 408 / #pages
  for i, p in ipairs(pages) do
    local x, y = 16 + (i - 0.5) * w, top + 50
    local id = p.id or "-"
    local c, bad = count[id] or 0, problem[id]
    G.ring(x, y, 28, c > 0 and 1 or 0, p.color)
    if not (p.image and picture(cr, p.image, x, y, 36)) then G.icon(p.icon or p.id or "link", x, y, 26, p.color) end
    G.text(p.name, x, top + 104, 13, c > 0 and C.text or C.muted, c > 0, "center")
    if c > 0 or bad == "login" then
      local s = bad and c == 0 and "!" or c > 99 and "99+" or tostring(c)
      local half = #s > 2 and 8 or #s > 1 and 4 or 0        -- wider badge for longer numbers
      cairo_new_path(cr)
      cairo_arc(cr, x + 22 + half, y - 21, 11, -math.pi / 2, math.pi / 2)
      cairo_arc(cr, x + 22 - half, y - 21, 11, math.pi / 2, 1.5 * math.pi)
      cairo_close_path(cr)
      G.color(C.panel); cairo_set_line_width(cr, 5); cairo_stroke_preserve(cr)
      G.color(C.text); cairo_fill(cr)
      G.text(s, x + 22, y - 16.5, 13, C.panel, true, "center")
    end
    G.area(16 + (i - 1) * w, top + 15, 16 + i * w - 1, top + 108, 1, "web", p.url)
  end
end

function M.draw(cr)
  G.panel(M.height())
  for i, pages in ipairs(rows) do draw_row(cr, pages, (i - 1) * 102) end
end

return M
end
