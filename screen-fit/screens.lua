-- How the Conky widgets adapt to the display. Used by both widgets.
-- Changes are picked up after:  ~/.config/conky/screen-fit/restart.sh
-- See what is detected with:    ~/.config/conky/screen-fit/show.sh
return {
  auto = true,        -- false: use scale, gap_x and gap_y from each widget's settings.lua

  -- The size you like on an ordinary, not extra sharp display. Every display gets
  -- the same size to the eye, made smaller only where it would not fit.
  size = 0.8,

  -- Your own choices for a display, by its resolution. Everything is optional:
  --   scale = 0.9                   fixed size for this display
  --   hide  = { "weather" }         cards to leave out: price, weather, messages, links, drives
  --   gap_x = 20, gap_y = 30        distance to the edges in pixels
  screens = {
    ["3440x1440"] = {},
    ["2880x1800"] = {},
    ["2560x1600"] = {},
    ["1920x1080"] = {},
  },
}
