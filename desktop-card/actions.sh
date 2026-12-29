#!/bin/bash
# Usage: actions.sh eject|unmount|mount|unlock|open|trash [DEVICE]
#        mount-open and unlock-open also show the drive afterwards
# Uses udisks, the same service the file manager uses, so no root is needed.
action=${1%-open} dev=$2
[ "$1" = "$action" ] || then_open=1
export LC_ALL=C
run="${XDG_RUNTIME_DIR:-$HOME/.config/conky/desktop-card}/desktop-card"

file_manager() {
  for p in nemo nautilus caja; do
    command -v $p >/dev/null && { setsid $p "$1" >/dev/null 2>&1 & return; }
  done
  setsid xdg-open "$1" >/dev/null 2>&1 &
}

if [ "$action" = trash ]; then file_manager trash:///; exit; fi
[[ $dev =~ ^[A-Za-z0-9-]+$ ]] && [ -b "/dev/$dev" ] || exit 1
mountpoint=$(findmnt -rnf -o TARGET --source "/dev/$dev" | head -n 1)
mountpoint=$(printf '%b' "$mountpoint")

if [ "$action" = open ]; then [ -n "$mountpoint" ] && file_manager "$mountpoint"; exit; fi

# One action at a time per drive, and a double click counts as one click.
exec 9> "$run/lock-$dev"
flock -n 9 || exit 0
say() { printf '%s %s\n' "$(date +%s)" "$1" > "$run/status-$dev"; }
finish() { [ -n "$1" ] && say "$1" || rm -f "$run/status-$dev"; sleep 2; exit; }

show() {
  [ -n "$then_open" ] || return
  local m; m=$(printf '%b' "$(findmnt -rnf -o TARGET --source "$1" | head -n 1)")
  [ -n "$m" ] && file_manager "$m"
}

case $action in
  eject)
    # everything on the same physical drive has to go, not only this partition
    disk=$(lsblk -snro KNAME,TYPE "/dev/$dev" | awk '$2 == "disk" { print $1; exit }')
    [ -n "$disk" ] || finish failed
    mounted=()
    while read -r k m; do
      case "$m" in
        "") ;;
        /media/*|/run/media/*|/mnt*) mounted+=("$k");;
        *) finish failed;;                                  # never a system disk
      esac
    done < <(lsblk -nro KNAME,MOUNTPOINT "/dev/$disk")
    say ejecting
    for k in "${mounted[@]}"; do
      if ! out=$(udisksctl unmount -b "/dev/$k" 2>&1); then
        case "$out" in *busy*) finish busy;; *) finish failed;; esac
      fi
    done
    while read -r t p; do
      [ "$t" = crypt ] || continue
      udisksctl lock -b "/dev/$p" >/dev/null 2>&1 || finish failed
    done < <(lsblk -nro TYPE,PKNAME "/dev/$disk")
    # Only real USB drives are switched off. A card reader would stay dead until
    # the next restart, so there the card is just unmounted.
    [ "$(lsblk -dnro TRAN "/dev/$disk")" = usb ] || finish
    udevadm info -q property -n "/dev/$disk" 2>/dev/null | grep -qE '^ID_DRIVE_(MEDIA_)?FLASH' && finish
    udisksctl power-off -b "/dev/$disk" >/dev/null 2>&1 || finish poweron
    finish;;
  unmount)
    case "$mountpoint" in /media/*|/run/media/*|/mnt*) ;; *) exit 1;; esac   # never a system disk
    say unmounting
    if ! out=$(udisksctl unmount -b "/dev/$dev" 2>&1); then
      case "$out" in *busy*) finish busy;; *) finish failed;; esac
    fi
    # an unlocked encrypted drive is locked again, like the file manager does
    if [ "$(lsblk -dno TYPE "/dev/$dev")" = crypt ]; then
      parent=$(ls "/sys/block/$dev/slaves" | head -n 1)
      udisksctl lock -b "/dev/$parent" >/dev/null 2>&1 || finish failed
    fi
    finish;;
  mount)
    say mounting
    udisksctl mount -b "/dev/$dev" >/dev/null 2>&1 && { show "/dev/$dev"; finish; }
    finish failed;;
  unlock)
    # The passphrase goes straight from the dialog to udisks; it is not stored
    # and does not show up in the process list.
    pass=$(LC_ALL= zenity --password --title="Unlock drive" 2>/dev/null) || finish
    say mounting
    if ! out=$(printf '%s' "$pass" | udisksctl unlock -b "/dev/$dev" --key-file /dev/stdin 2>&1); then
      unset pass
      case "$out" in *"not permitted"*|*passphrase*|*password*) finish wrong;; *) finish failed;; esac
    fi
    unset pass
    clear=$(printf '%s' "$out" | sed -n 's/^Unlocked .* as \(\/dev\/[^ ]*[^ .]\)\.*$/\1/p')
    # the desktop may already have mounted it by itself
    sleep 1
    [ -n "$(findmnt -rn --source "$clear")" ] || udisksctl mount -b "$clear" >/dev/null 2>&1 || finish failed
    show "$clear"
    finish;;
esac
