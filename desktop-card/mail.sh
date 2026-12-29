#!/bin/bash
# Usage: mail.sh OUTPUT DAYS primary|all MARKTPLAATS_SENDER TWEAKERS_SENDER
# Counts unread mail in the mailboxes set up with mail-setup.sh. It only asks
# the server for numbers: no mail is opened, changed or marked as read.
out=$1 days=$2 tabs=$3 mp=$4 tw=$5
D=$(cd "$(dirname "$0")" && pwd)
umask 077
exec 9> "$out.lock"; flock -n 9 || exit 0
since=$(LC_ALL=C date -d "$days days ago" +%d-%b-%Y)
esc() { printf '%s' "$1" | sed 's/[\\"]/\\&/g'; }

result=
for id in gmail proton; do
  [ -s "$D/accounts/$id" ] || continue
  { read -r url; read -r user; read -r pass; } < "$D/accounts/$id"
  extra=
  [ $id = gmail ] && [ "$tabs" = primary ] && extra=' X-GM-RAW \"category:primary\"'
  # The password goes to curl over stdin, so it never shows up in the process list.
  answer=$(
    first=1
    for q in "$extra" " FROM \\\"$mp\\\"" " FROM \\\"$tw\\\""; do
      [ -n "$first" ] || echo next
      first=
      printf 'silent\nmax-time = 20\nurl = "%s/INBOX"\nuser = "%s:%s"\n' "$url" "$(esc "$user")" "$(esc "$pass")"
      # Proton Bridge runs on this computer and has its own certificate
      case "$url" in imap://127.0.0.1:*) printf 'ssl-reqd\ninsecure\n';; esac
      printf 'request = "SEARCH UNSEEN SINCE %s%s"\n' "$since" "$q"
    done | curl -K - 2>/dev/null
    echo "exit ${PIPESTATUS[1]}"
  )
  code=${answer##*exit }
  if [ "$code" = 0 ]; then
    n=($(printf '%s\n' "$answer" | tr -d '\r' | awk '/^\* SEARCH/ { print NF - 2 }'))
    result+="$id ${n[0]:-0}"$'\n'"marktplaats ${n[1]:-0}"$'\n'"tweakers ${n[2]:-0}"$'\n'
  elif [ "$code" = 67 ]; then result+="$id login"$'\n'
  else
    # not reachable right now: keep its previous number, the other mailbox goes on
    old=$(grep -m 1 "^$id " "$out" 2>/dev/null)
    result+="${old:-$id offline}"$'\n'
  fi
done
printf '%s' "$result" > "$out.new" && mv -f "$out.new" "$out"
