#!/bin/bash
# Phase 5: system settings. Shows every change and asks y/n for each one.
#   bash 20-system-settings.sh show     only shows the changes
#   sudo bash 20-system-settings.sh     shows, asks, applies
# Safe to run more than once: what is already done is skipped.
OLD=/mnt/old            # old system, must be mounted read-only
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
W11=EA8C046E8C043799    # UUID of the Windows partition
OUT="$(cd "$(dirname "$0")" && pwd)/20-output.txt"
RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || { echo "This is Mint $RELEASE, not $MINT. Stopping."; exit 1; }
findmnt -no OPTIONS "$OLD" | tr , '\n' | grep -qx ro || { echo "$OLD is not mounted read-only. Stopping."; exit 1; }
SHOW=; [ "$1" = show ] && SHOW=1
[ -n "$SHOW" ] || [ "$(id -u)" = 0 ] || { echo "Please run with sudo, or add the word show."; exit 1; }
[ -n "$SHOW" ] || echo "== $(date '+%F %T')" > "$OUT"
log() { echo "$1"; [ -n "$SHOW" ] || echo "$1" >> "$OUT"; }
title() { echo; echo "=== $1"; }
ask() { [ -n "$SHOW" ] && return 1; local a; read -r -p ">>> Apply this? [y/n] " a; [[ $a = [yY]* ]] || { log "skipped  $1"; return 1; }; }
result() { if [ "$1" = 0 ]; then log "ok       $2"; else log "PROBLEM  $2"; fi; }
H="/home/$OLDUSER"

title "1. Windows partition: /mnt/W11 (needed by ~/R and FreeFileSync, not mounted automatically)"
LINE="/dev/disk/by-uuid/$W11 /mnt/W11 auto nosuid,nodev,nofail,x-gvfs-name=Win11,x-gvfs-icon=Win11,x-gvfs-symbolic-icon=Win11,noauto 0 0"
if grep -q "$W11" /etc/fstab; then log "already  W11 line"
elif [ ! -e "/dev/disk/by-uuid/$W11" ]; then log "PROBLEM  Windows partition not found"
else echo "new folder /mnt/W11; new line at the end of /etc/fstab:"; echo "+$LINE"
  echo "also copies mountW11.sh and unmountW11.sh to your home folder (used by the two desktop icons)"
  if ask "W11 line"; then
    mkdir -p /mnt/W11 && printf '\n# Windows 11 (migrated)\n%s\n' "$LINE" >> /etc/fstab && systemctl daemon-reload &&
    cp -p "$OLD$H/mountW11.sh" "$OLD$H/unmountW11.sh" "$H/" && findmnt --verify | tail -1; result $? "W11 line"; fi; fi

title "2. Firewall: on, incoming connections blocked, outgoing allowed (the old system allowed incoming)"
if grep -q '^ENABLED=yes' /etc/ufw/ufw.conf; then log "already  firewall"
else printf -- '/etc/ufw/ufw.conf\n-ENABLED=no\n+ENABLED=yes\n'; if ask "firewall"; then ufw --force enable; result $? "firewall"; ufw status verbose | head -4; fi; fi

title "3. USB access for 8 Nonlinear Labs devices"
F=/etc/udev/rules.d/99-nonlinear-labs.rules
if cmp -s "$OLD$F" $F; then log "already  udev rules"
else echo "new file $F:"; cut -c1-130 "$OLD$F" | sed 's/^/+/' | grep -v '^+$'; if ask "udev rules"; then install -m 644 "$OLD$F" $F && udevadm control --reload && udevadm trigger --subsystem-match=usb; result $? "udev rules"; fi; fi

title "4. sshfs and bindfs: other users may access mounts if you ask for it"
if grep -q '^user_allow_other' /etc/fuse.conf; then log "already  fuse.conf"
else printf -- '/etc/fuse.conf\n-#user_allow_other\n+user_allow_other\n'; if ask "fuse.conf"; then sed -i 's/^#user_allow_other/user_allow_other/' /etc/fuse.conf && grep -q '^user_allow_other' /etc/fuse.conf; result $? "fuse.conf"; fi; fi

title "5. Old name qemu-arm-static for the ARM translator (C15-stm-firmware looks for it)"
if command -v qemu-arm-static >/dev/null; then log "already  qemu-arm-static"
else echo "new link /usr/local/bin/qemu-arm-static -> /usr/bin/qemu-arm"; if ask "qemu-arm-static"; then ln -s /usr/bin/qemu-arm /usr/local/bin/qemu-arm-static; result $? "qemu-arm-static"; fi; fi

title "6. Nine WLAN connections, with their passwords, for the present WLAN adapter"
ADAPTER=$(basename "$(dirname "$(ls -d /sys/class/net/*/wireless 2>/dev/null | head -1)")")
if [ -z "$SHOW" ]; then
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; mkdir -p "$T/etc/netplan"; n=0
  for f in "$OLD"/etc/netplan/90-NM-*.yaml; do
    grep -q '^ *wifis:' "$f" || continue
    g=/etc/netplan/$(basename "$f"); [ -e "$g" ] && continue
    # only the adapter name inside "match:" changes
    sed -E "/^ *match: *\$/{n;s/^( *name: ).*/\1\"$ADAPTER\"/}" "$f" > "$T$g"; chmod 600 "$T$g"; n=$((n+1)); done
  if [ $n = 0 ]; then log "already  WLAN connections"
  elif [ -z "$ADAPTER" ]; then log "PROBLEM  no WLAN adapter found"
  elif ! netplan generate --root-dir "$T" 2> "$T/err"; then log "PROBLEM  WLAN: netplan does not accept the files, nothing copied"
  else
    for f in "$T"/etc/netplan/*.yaml; do echo "new file /etc/netplan/$(basename "$f"): $(grep -A1 -m1 'access-points:' "$f" | tail -1 | tr -d ' :'), adapter $(grep -A1 -m1 'match:' "$f" | tail -1 | sed 's/.*name: *//')"; done
    if ask "WLAN connections"; then cp -p "$T"/etc/netplan/*.yaml /etc/netplan/ && chown root:root /etc/netplan/*.yaml && netplan generate && nmcli connection reload; result $? "WLAN connections ($n)"; nmcli -t -f NAME,TYPE con show | grep wireless; fi; fi
else echo "adapter: $ADAPTER; the list needs sudo and appears before the question"; fi

title "7. Printer Oki B430 at 192.168.0.100, as default printer"
if lpstat -v Oki-B430 >/dev/null 2>&1; then log "already  printer"
else
  M=$(lpinfo -m 2>/dev/null | awk '/oki-b430\/expert/{print $1; exit}')
  P=$(sed -n 's/^\*DefaultPageSize: *//p' "$OLD/etc/cups/ppd/Oki-B430.ppd" 2>/dev/null | head -1)
  echo "new printer Oki-B430, driver $M, paper ${P:-A4}"
  if ask "printer"; then lpadmin -p Oki-B430 -D "Oki B430" -E -v socket://192.168.0.100:9100 -m "$M" -o "PageSize=${P:-A4}" && lpadmin -d Oki-B430; result $? "printer"; fi; fi
[ -n "$SHOW" ] || { chown "$OLDUSER": "$OUT"; echo; echo "== Summary"; cat "$OUT"; }
