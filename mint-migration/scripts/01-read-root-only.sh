#!/bin/bash
# Reads the parts of the OLD system that need root. Changes nothing except its
# own output file. Prints no passwords or keys. Run: sudo bash 01-read-root-only.sh
OLD=/mnt/old
OLDUSER=ksl
MINT=27
OUT="$(cd "$(dirname "$0")" && pwd)/01-output.txt"

[ "$(id -u)" = 0 ] || { echo "Please run with sudo."; exit 1; }
findmnt -no OPTIONS "$OLD" | tr ',' '\n' | grep -qx ro || { echo "$OLD is not mounted read-only. Stopping."; exit 1; }
H="$OLD/home/$OLDUSER"
mask() { sed -E 's#//[^/@ ]+@#//***@#g; s/((pass(word)?|psk|token|secret|key)[a-z_-]*["'"'"']?[ =:]+)[^ ]+/\1***/Ig'; }

{
echo "== Podman storage in home, true size"
du -sh "$H/.local/share/containers" "$H/.local/share/containers/storage/overlay"
echo "== System-wide container storage"
for d in containers docker containerd; do
  [ -d "$OLD/var/lib/$d" ] && du -h --max-depth=2 "$OLD/var/lib/$d" | sort -rh | head -12
done
ls -la "$OLD/var/lib/containers/storage/volumes" 2>/dev/null
echo "== /root"
du -ah --max-depth=1 "$OLD/root" | sort -rh | head -25
echo "== Crontabs (secrets masked)"
for f in "$OLD"/var/spool/cron/crontabs/*; do
  [ -f "$f" ] && { echo "-- $(basename "$f")"; grep -vE '^\s*(#|$)' "$f" | mask; }
done
echo "== sudoers, active lines"
for f in "$OLD"/etc/sudoers "$OLD"/etc/sudoers.d/*; do
  echo "-- $f"; grep -vE '^\s*(#|$)' "$f"
done
echo "== Printers"
grep -E '^(<|Info|Location|MakeModel|DeviceURI)' "$OLD/etc/cups/printers.conf" | mask
echo "== Network connections: names and types only"
for f in "$OLD"/etc/netplan/90-NM-*.yaml; do
  echo "$(basename "$f"): $(grep -oE '^  (wifis|ethernets|tunnels|bridges|vlans|nm-devices)|^ +name: .*' "$f" | tr -s ' ' | paste -sd' ')"
done
ls "$OLD/etc/NetworkManager/system-connections"
echo "== Firewall rules (ufw)"
grep -h '^### tuple' "$OLD/etc/ufw/user.rules" "$OLD/etc/ufw/user6.rules"
echo "== fwupd.conf differences"
diff "$OLD/etc/fwupd/fwupd.conf" /etc/fwupd/fwupd.conf
echo "== done"
} > "$OUT" 2>&1
[ -n "$SUDO_USER" ] && chown "$SUDO_USER": "$OUT"
echo "Finished. Result: $OUT"
