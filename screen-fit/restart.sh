#!/bin/sh
# Restarts both widgets, as far as they are installed.
for w in ha-energy desktop-card; do
  s="$HOME/.config/conky/$w/start.sh"
  if [ -x "$s" ]; then setsid "$s" >/dev/null 2>&1 & fi
done

