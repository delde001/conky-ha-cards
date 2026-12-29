-- Everything you are likely to change lives here.
-- Restart the widget after editing:  ~/.config/conky/desktop-card/start.sh
return {
  alignment = "top_left",
  gap_x = 40,
  gap_y = 60,
  monitor = 0,

  scale = 1.0,             -- 0.8 = smaller, 1.25 = larger
  opacity = 0.86,          -- card background: 0 = invisible, 1 = solid
  font = "Inter",
  cjk_font = "Noto Sans CJK JP",   -- for titles that are not in Latin script

  -- Clock and music
  time_format = "%H:%M",   -- "%I:%M" for a 12-hour clock
  time_size = 62,
  days = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" },
  months = { "January", "February", "March", "April", "May", "June", "July",
    "August", "September", "October", "November", "December" },
  show_player = true,      -- the music part hides itself when nothing is playing
  player = "",             -- e.g. "spotify"; empty = whichever player is active

  -- Computer
  on_click = "superlight", -- program to open when you click the computer card; "" = nothing
  disk = "/",              -- which disk to show, e.g. "/home"
  network = "",            -- e.g. "wlan0"; empty = the active connection
  history_seconds = 120,   -- length of the network graph

  labels = { cpu = "CPU", memory = "Memory", disk = "Disk", of = "of",
    up = "Up", busiest = "Busiest:", day = "d", hour = "h", minute = "min" },

  colors = {
    day = 0xF5B942, player = 0xF5B942,
    cpu = 0xF0705E, memory = 0x7FB0FF, disk = 0x4FC3A1,
    down = 0x6FBEF5, upload = 0xC9A2F7,
  },
}
