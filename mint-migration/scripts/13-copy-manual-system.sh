#!/bin/bash
# Phase 4: manually installed programs, the part outside the home folder.
#   bash 13-copy-manual-system.sh              dry run, changes nothing
#   sudo bash 13-copy-manual-system.sh copy    copies and compares
# Safe to run more than once. Deletes nothing on the new system.
OLD=/mnt/old            # old system, must be mounted read-only
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
MODE="${1:-dry}"
OUT="$(cd "$(dirname "$0")" && pwd)/13-output.txt"

RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || { echo "This is Mint $RELEASE, not $MINT. Stopping."; exit 1; }
findmnt -no OPTIONS "$OLD" | tr , '\n' | grep -qx ro || { echo "$OLD is not mounted read-only. Stopping."; exit 1; }
ITEMS=(/opt/st /opt/FreeFileSync /usr/local/STMicroelectronics
  /usr/local/bin/clang-format-all.sh /usr/local/bin/freecad /usr/local/bin/FreeFileSync /usr/local/bin/freefilesync
  /usr/share/applications/FreeFileSync.desktop /usr/share/applications/st-stm32cubeide-1.19.0.desktop)
bad=0
case $MODE in
dry)
  for i in "${ITEMS[@]}"; do
    [ -e "$OLD$i" ] || [ -L "$OLD$i" ] || { echo "PROBLEM $i: missing on the old system"; bad=1; continue; }
    printf '%-55s %8s files %7s MB  exists on new system: %s\n' "$i" "$(find "$OLD$i" -type f 2>/dev/null | wc -l)" \
      "$(du -sm "$OLD$i" 2>/dev/null | cut -f1)" "$([ -e "$i" ] && echo yes || echo no)"; done ;;
copy)
  [ "$(id -u)" = 0 ] || { echo "Please run with sudo."; exit 1; }
  { for i in "${ITEMS[@]}"; do
      # --relative with /./ recreates the same path below /
      rsync -aHAX --numeric-ids --relative --no-implied-dirs "$OLD/.$i" / || { echo "PROBLEM $i"; bad=1; }
      d=$(rsync -aHAXn --numeric-ids --relative --no-implied-dirs --checksum --itemize-changes "$OLD/.$i" /)
      [ -z "$d" ] && echo "equal   $i" || { echo "DIFFERS $i"; head -5 <<<"$d"; bad=1; }; done
    chmod 755 /usr/local/bin/clang-format-all.sh     # was writable by everyone
    update-desktop-database -q /usr/share/applications
    [ $bad = 0 ] && echo "== copy: no problems" || echo "== copy: PROBLEMS, see above"
  } 2>&1 | tee "$OUT"
  [ -n "$SUDO_USER" ] && chown "$SUDO_USER": "$OUT" ;;
*) echo "Unknown mode $MODE"; exit 1 ;;
esac
