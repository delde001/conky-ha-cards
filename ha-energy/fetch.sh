#!/bin/sh
# Usage: fetch.sh OUTPUT_FILE ENTITY...   Reads the "url" and "token" files next to it.
# An entity written as daily:weather.x asks for that entity's daily forecast.
dir=$(dirname "$0"); out=$1; shift
umask 077
url=$(tr -d ' \r\n' < "$dir/url"); url=${url%/}
token=$(tr -d ' \r\n' < "$dir/token")
tmp="$out.$$"
trap 'rm -f "$tmp"' EXIT
# The token goes to curl over stdin, so it never shows up in the process list.
{
  first=1
  for e in "$@"; do
    [ -n "$first" ] || echo next
    first=
    printf 'silent\nmax-time = 4\noutput = "-"\nwrite-out = "\\nHTTP %%{http_code}\\n"\n'
    printf 'header = "Authorization: Bearer %s"\n' "$token"
    case "$e" in
      daily:*)
        printf 'url = "%s/api/services/weather/get_forecasts?return_response"\n' "$url"
        printf 'header = "Content-Type: application/json"\n'
        printf 'data = "{\\"entity_id\\": \\"%s\\", \\"type\\": \\"daily\\"}"\n' "${e#daily:}";;
      *) printf 'url = "%s/api/states/%s"\n' "$url" "$e";;
    esac
  done
} | curl -K - > "$tmp" 2>/dev/null
mv -f "$tmp" "$out"
