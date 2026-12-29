-- Settings for the drives and trash card. Its size and font follow settings.lua.
-- Restart the widget after editing:  ~/.config/conky/desktop-card/start.sh
return {
  show = true,             -- false hides the drives and trash card
  max_drives = 6,
  hide = {},               -- names to leave out, e.g. { "Backup", "WINDOWS" }
  show_nvme = false,
  show_trash = true,

  labels = {
    of = "of", free = "free", mounted = "Mounted", unmounted = "Not mounted",
    safe = "Safe to unplug", locked = "Locked",
    unmounting = "Unmounting, do not unplug…", mounting = "Mounting…",
    ejecting = "Ejecting, do not unplug…", poweron = "Safe to unplug, but still has power",
    busy = "In use, close its files first", failed = "That did not work",
    wrong = "Wrong passphrase", drive = "Drive",
    trash = "Trash", empty = "Empty", item = "item", items = "items",
  },

  colors = { drive = 0x4FC3A1, full = 0xF0705E, locked = 0xC9A2F7, trash = 0xF5B942, warn = 0xFFB37A },
}
