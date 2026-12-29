#!/bin/bash
# Puts the desktop icons back to the saved layout (Xfce 4.20 format).
#   restore-icons.sh         restore, runs at login
#   restore-icons.sh save    save the present layout as the new one
B=~/.config/xfce4/desktop-bak/icons.screen0.yaml
F=~/.config/xfce4/desktop/icons.screen0.yaml
if [ "$1" = save ]; then cp "$F" "$B" && echo "Layout saved."; exit; fi
[ -s "$B" ] || exit 1
# The desktop writes the file when it quits, so stop it first, then copy.
xfdesktop --quit
for i in $(seq 20); do pgrep -u "$USER" -x xfdesktop >/dev/null || break; sleep 0.25; done
cp "$B" "$F"
setsid -f xfdesktop >/dev/null 2>&1 </dev/null
