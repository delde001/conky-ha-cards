#!/bin/bash
# Sets up the mailboxes for the unread counts. Run it again to change or remove one.
D=$(cd "$(dirname "$0")" && pwd)
umask 077
mkdir -p "$D/accounts"; chmod 700 "$D/accounts"
esc() { printf '%s' "$1" | sed 's/[\\"]/\\&/g'; }

setup() {   # id, name, server
  local id=$1 name=$2 url=$3 a user pass local_opts= code
  echo
  if [ -s "$D/accounts/$id" ]; then
    read -rp "$name is set up. Keep, change or remove it? [K/c/r] " a
    case "$a" in [rR]*) rm -f "$D/accounts/$id"; echo "Removed."; return;; [cC]*) ;; *) return;; esac
  else
    read -rp "Show the unread count for $name? [y/N] " a
    case "$a" in [yY]*) ;; *) return;; esac
  fi
  printf '%b\n' "$4"
  read -rp "Mail address or user name: " user
  read -rsp "Password (stays hidden while you paste): " pass; echo
  [ "$id" = gmail ] && pass=${pass// /}
  case "$url" in imap://127.0.0.1:*) local_opts=$'ssl-reqd\ninsecure';; esac
  printf 'silent\nmax-time = 20\nurl = "%s"\nuser = "%s:%s"\nrequest = "NOOP"\n%s\n' \
    "$url" "$(esc "$user")" "$(esc "$pass")" "$local_opts" | curl -K - >/dev/null 2>&1
  code=${PIPESTATUS[1]}
  case $code in
    0) printf '%s\n%s\n%s\n' "$url" "$user" "$pass" > "$D/accounts/$id"; echo "It works, saved.";;
    67) echo "The user name or password was not accepted. Nothing was saved.";;
    *) echo "Could not reach the mail server (error $code). Nothing was saved.";;
  esac
}

setup gmail Gmail "${GMAIL_SERVER:-imaps://imap.gmail.com}" \
  "This needs an app password, not your normal password. You need 2-Step Verification for it.\nCreate one at https://myaccount.google.com/apppasswords"
setup proton "Proton Mail" "${PROTON_SERVER:-imap://127.0.0.1:1143}" \
  "This needs the Proton Mail Bridge app (paid Proton plans) running on this computer.\nUse the user name and password that Bridge shows, not your Proton password."
rm -f "${XDG_RUNTIME_DIR:-$D}/desktop-card/mail"
