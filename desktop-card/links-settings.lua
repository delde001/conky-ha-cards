-- An extra row of buttons below the messages row.
-- Restart the widget after editing:  ~/.config/conky/desktop-card/start.sh
return {
  show = false,             -- true shows this row

  -- url:   a web page or an obsidian:// link, with %20 for every space
  -- icon:  a name from icons.lua, such as "cloud", "folder" or "link"
  -- image: instead of an icon, a PNG in this folder or a full path
  pages = {
    { name = "Cloud",  url = "https://cloud.example.com",                  icon = "cloud",  color = 0x6FBEF5 },
    { name = "Notes",  url = "obsidian://open?vault=Notes&file=To%20Do",   icon = "folder", color = 0x9B7BFF },
    { name = "Map",    url = "https://www.openstreetmap.org",              icon = "link",   color = 0x4FC3A1 },
  },
}
