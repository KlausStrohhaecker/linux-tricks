#!/bin/bash
# Phase 3, group 2: the larger programs. Needs 02-sources-and-tools.sh first.
# Run: sudo bash 03-main-programs.sh      Safe to run more than once.
OLD=/mnt/old            # old system (not used by this script)
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
OUT="$(cd "$(dirname "$0")" && pwd)/03-output.txt"

RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || { echo "This is Mint $RELEASE, not $MINT. Stopping."; exit 1; }
[ "$(id -u)" = 0 ] || { echo "Please run with sudo."; exit 1; }
id "$OLDUSER" >/dev/null || exit 1

# No question windows: packages use their default answers.
export DEBIAN_FRONTEND=noninteractive

BROWSER="brave-browser"
KICAD="kicad gerbv"
QTCREATOR="qtcreator"
VIRTUALBOX="virtualbox-7.2"
OFFICE="inkscape okular nextcloud-desktop proton-vpn-gnome-desktop"
PODMAN="podman uidmap"
WINE="wine wine64 wine32:i386 winetricks"
GROUPS_ALL="BROWSER KICAD QTCREATOR VIRTUALBOX OFFICE PODMAN WINE"

{
echo "== $(date '+%F %T') Updating package lists"
# wine32 needs the 32-bit packages; already enabled on Mint 27, harmless to repeat
dpkg --add-architecture i386
apt-get update || echo "WARNING: apt-get update reported errors, see above"
for group in $GROUPS_ALL; do
  echo "== Installing $group"
  # shellcheck disable=SC2086
  apt-get install -y ${!group} || echo "WARNING: group $group failed"
done
echo "== VirtualBox: USB access for $OLDUSER"
if getent group vboxusers >/dev/null; then usermod -aG vboxusers "$OLDUSER" && id -nG "$OLDUSER"
else echo "WARNING: group vboxusers does not exist"; fi
echo "== Result"
for group in $GROUPS_ALL; do for p in ${!group}; do
  dpkg-query -W -f='${Status} ${Version}\n' "$p" 2>/dev/null | grep '^install ok installed' | sed "s/^install ok installed/ok      $p/" | grep . || echo "MISSING $p"
done; done
echo "VirtualBox kernel module: $(modinfo -F version vboxdrv 2>/dev/null || echo MISSING)"
} 2>&1 | tee "$OUT"
[ -n "$SUDO_USER" ] && chown "$SUDO_USER": "$OUT"
echo; echo "Finished. Log: $OUT"
