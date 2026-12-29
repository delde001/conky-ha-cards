-- Drives and trash card. Loaded by desktop-card.lua, which passes in the drawing tools.
return function(S, RUN, G)
local M = {}
local K, L, C = S.colors, S.labels, G.C
-- Added later, so an older drives-settings.lua keeps working
L.ejecting = L.ejecting or "Ejecting, do not unplug…"
L.poweron = L.poweron or "Safe to unplug, but still has power"
local cr
local color, text, fitted, icon, ring, panel, area = G.color, G.text, G.fitted, G.icon, G.ring, G.panel, G.area

-- ---------- finding the drives ----------
local function lines_of(cmd)
  local t, p = {}, io.popen(cmd .. " 2>/dev/null")
  if p then for l in p:lines() do t[#t + 1] = l end; p:close() end
  return t
end
local function quote(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

local LSBLK = "timeout 3 lsblk -P -b -o KNAME,PKNAME,TYPE,FSTYPE,LABEL,PARTLABEL,PARTTYPE,SIZE,FSSIZE,FSUSED,MOUNTPOINT,HOTPLUG,TRAN,MODEL"
local CRYPT = { crypto_LUKS = true, BitLocker = true }
local SKIP_FS = { swap = true, LVM2_member = true, linux_raid_member = true, zfs_member = true, squashfs = true }
local SKIP_PART = {                       -- boot and reserved partitions
  ["c12a7328-f81f-11d2-ba4b-00a0c93ec93b"] = true, ["0xef"] = true,
  ["e3c9e316-0b5c-4db8-817d-f92df00215ae"] = true, ["de94bba4-06d1-4d40-a16a-bfd50179d6ac"] = true,
}
-- mounted here = part of the system, so never offered for unmounting
local function is_system(m)
  if m == "" or m:find("^/media/") or m:find("^/run/media/") or m:find("^/mnt") then return false end
  return true
end

local function find_drives()
  local rows, by = {}, {}
  for _, l in ipairs(lines_of(LSBLK)) do
    local r = {}
    for k, v in l:gmatch('([%w_:%-]+)="(.-)"') do
      r[k] = v:gsub("\\x(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
    end
    if r.KNAME and r.KNAME:find("^[%w%-]+$") then
      rows[#rows + 1] = r
      by[r.KNAME] = by[r.KNAME] or r
    end
  end
  local function disk_of(r)               -- the physical drive a partition is on
    local n = 0
    while by[r.PKNAME] and n < 8 do r = by[r.PKNAME]; n = n + 1 end
    return r
  end
  local system, in_use, has_child = {}, {}, {}
  for _, r in ipairs(rows) do
    local d = disk_of(r).KNAME
    if is_system(r.MOUNTPOINT) then system[d] = true end
    if r.MOUNTPOINT ~= "" or r.TYPE == "crypt" then in_use[d] = true end
    if r.PKNAME ~= "" then has_child[r.PKNAME] = true end
  end
  local hidden = {}
  for _, n in ipairs(S.hide) do hidden[n] = true end

  local out, seen = {}, {}
  for _, r in ipairs(rows) do
    local disk = disk_of(r)
    local locked = CRYPT[r.FSTYPE] and not has_child[r.KNAME]
    local usable = r.FSTYPE ~= "" and not SKIP_FS[r.FSTYPE] and not CRYPT[r.FSTYPE]
    if (locked or usable) and not seen[r.KNAME] and r.TYPE ~= "loop" and not r.KNAME:find("^zram")
       and not system[disk.KNAME] and not SKIP_PART[r.PARTTYPE:lower()]
       and (S.show_nvme or not disk.KNAME:find("^nvme")) then
      seen[r.KNAME] = true
      local size = tonumber(r.SIZE) or 0
      local name = r.LABEL
      if name == "" and r.TYPE == "crypt" and by[r.PKNAME] then name = by[r.PKNAME].LABEL end
      if name == "" then name = r.PARTLABEL end
      if name == "" or name == "Basic data partition" then name = disk.MODEL:gsub("%s+$", "") end
      if name == "" then name = L.drive end
      if not hidden[name] then
        out[#out + 1] = { dev = r.KNAME, name = name, size = size, locked = locked,
          mounted = r.MOUNTPOINT ~= "", used = tonumber(r.FSUSED), total = tonumber(r.FSSIZE),
          hotplug = disk.HOTPLUG == "1", usb = disk.TRAN == "usb", mount = r.MOUNTPOINT, idle = not in_use[disk.KNAME] }
      end
    end
  end
  return out
end

-- ---------- trash ----------
local function count_trash(drives)
  local uid = lines_of("id -u")[1] or "0"
  local base = os.getenv("XDG_DATA_HOME") or os.getenv("HOME") .. "/.local/share"
  local dirs = { quote(base .. "/Trash/files") }
  for _, d in ipairs(drives) do
    if d.mounted then
      dirs[#dirs + 1] = quote(d.mount .. "/.Trash-" .. uid .. "/files")
      dirs[#dirs + 1] = quote(d.mount .. "/.Trash/" .. uid .. "/files")
    end
  end
  local n = lines_of("timeout 3 find " .. table.concat(dirs, " ") .. " -mindepth 1 -maxdepth 1 -printf x | wc -c")[1]
  return tonumber(n) or 0
end

-- what actions.sh is doing with a drive, or the error it just had
local function status_of(dev)
  local f = io.open(RUN .. "/status-" .. dev, "r")
  if not f then return nil end
  local time, kind = f:read("*a"):match("^(%d+) (%a+)"); f:close()
  if not time then return nil end
  local age = os.time() - tonumber(time)
  local working = kind == "unmounting" or kind == "mounting" or kind == "ejecting"
  if age > (working and 600 or 8) then return nil end
  return kind, working
end

local function bytes(v)
  if v >= 999.5e9 then return string.format("%.1f TB", v / 1e12) end
  if v >= 1e9 then return string.format(v < 9.95e9 and "%.1f GB" or "%.0f GB", v / 1e9) end
  return string.format("%.0f MB", v / 1e6)
end

local ROW, TOP = 72, 12
local drives, trash, tick = {}, 0, 0

function M.update()
  drives = find_drives()
  if tick % 5 == 0 then trash = S.show_trash and count_trash(drives) or 0 end
  tick = tick + 1
end

function M.height()
  local rows = math.min(#drives, S.max_drives) + (S.show_trash and 1 or 0)
  return rows > 0 and 2 * TOP + rows * ROW or 0
end

-- areas: the left part opens the drive. The round button on the right ejects a USB drive;
-- other drives have no power switch, so there it (un)mounts.
local function draw_drive(d, y)
  local kind, working = status_of(d.dev)
  local part = d.mounted and d.total and d.total > 0 and (d.used or 0) / d.total or 0
  local col = d.locked and K.locked or not d.mounted and C.idle or part >= 0.9 and K.full or K.drive
  ring(52, y, 26, part, col)
  icon(d.locked and "lock" or d.hotplug and "usb" or "drive", 52, y, 24, d.mounted and col or d.locked and col or C.muted)
  fitted(d.name, 94, y - 4, 16, d.mounted and C.text or C.muted, true, 232)
  local s, sc = nil, C.muted
  if kind then s, sc = L[kind], K.warn
  elseif d.mounted then
    s = d.used and d.total and bytes(d.used) .. " " .. L.of .. " " .. bytes(d.total) or L.mounted
  elseif d.locked then s = (d.idle and d.hotplug and L.safe or L.locked) .. " · " .. bytes(d.size)
  else s = (d.idle and d.hotplug and L.safe or L.unmounted) .. " · " .. bytes(d.size) end
  fitted(s, 94, y + 17, 13, sc, false, 232)
  if working then return end
  cairo_new_path(cr); cairo_arc(cr, 388, y, 22, 0, 2 * math.pi)
  color(C.node); cairo_fill_preserve(cr)
  color(C.idle, 0.6); cairo_set_line_width(cr, 1.5); cairo_stroke(cr)
  local name = d.mounted and "unmount" or d.locked and "unlock" or "mount"
  local button = d.usb and "eject" or name
  icon((d.usb or d.mounted) and "eject" or name, 388, y, 22, (d.usb or d.mounted) and C.text or C.muted)
  area(350, y - 34, 428, y + 34, 1, button, d.dev)
  area(350, y - 34, 428, y + 34, 3, button, d.dev)          -- right mouse button works there too
  area(12, y - 34, 349, y + 34, 1, d.mounted and "open" or name .. "-open", d.dev)
end

function M.draw(context)
  cr = context
  local n = math.min(#drives, S.max_drives)
  panel(M.height())
  for i = 1, n do draw_drive(drives[i], TOP + (i - 0.5) * ROW) end
  if not S.show_trash then return end
  if n > 0 then
    color(C.idle, 0.35); cairo_set_line_width(cr, 1); cairo_new_path(cr)
    cairo_move_to(cr, 24, TOP + n * ROW); cairo_line_to(cr, 416, TOP + n * ROW); cairo_stroke(cr)
  end
  local y = TOP + (n + 0.5) * ROW
  ring(52, y, 26, 0, trash > 0 and K.trash or C.idle)
  icon(trash > 0 and "trash" or "trash_empty", 52, y, 24, trash > 0 and K.trash or C.muted)
  text(L.trash, 94, y - 4, 16, C.text, true)
  text(trash == 0 and L.empty or trash .. " " .. (trash == 1 and L.item or L.items), 94, y + 17, 13, C.muted)
  icon("folder", 388, y, 24, C.muted)
  area(12, y - 34, 428, y + 34, 1, "trash")
end

return M
end
