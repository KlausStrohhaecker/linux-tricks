#!/bin/bash
# Phase 4: the whole rootless Podman storage, then removes the images you dropped with podman.
#   sudo bash 14-copy-containers.sh        dry run, changes nothing
#   sudo bash 14-copy-containers.sh copy   copies and compares
# Safe to run more than once: stops if the images you keep are already here.
OLD=/mnt/old            # old system, must be mounted read-only
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
MODE="${1:-dry}"
# Dropped: nl-usb-host-builder, its two unnamed layers, clang-p2996
DROP="bf3dbf3a1373 57c3abd7e99c 3e1b5043f810 3c68329c3da4"
OUT="$(cd "$(dirname "$0")" && pwd)/14-output.txt"
S="$OLD/home/$OLDUSER/.local/share/containers/storage"
D="/home/$OLDUSER/.local/share/containers/storage"

stop() { echo "$1 Stopping."; exit 1; }
RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || stop "This is Mint $RELEASE, not $MINT."
[ "$(id -u)" = 0 ] || stop "Please run with sudo."
findmnt -no OPTIONS "$OLD" | tr , '\n' | grep -qx ro || stop "$OLD is not mounted read-only."
[ -d "$S/overlay" ] || stop "No Podman storage found in $S."
for f in subuid subgid; do
  [ "$(grep "^$OLDUSER:" "$OLD/etc/$f")" = "$(grep "^$OLDUSER:" /etc/$f)" ] || stop "/etc/$f differs between the systems."; done
pgrep -u "$OLDUSER" -x 'podman|conmon|catatonit' >/dev/null && stop "Podman is still running for $OLDUSER."
# The copy replaces the new storage, so it must not hold anything of its own.
ids() { [ -s "$1" ] && jq -r '.[].id' "$1" | sort; }
[ -z "$(ids "$D/overlay-containers/containers.json")" ] || stop "The new system already has containers."
[ -z "$(comm -13 <(ids "$S/overlay-images/images.json") <(ids "$D/overlay-images/images.json"))" ] || stop "The new system has images of its own."
[ -z "$(ls -A "$D/volumes" 2>/dev/null)" ] || stop "The new system already has volumes."

want=$(ids "$S/overlay-images/images.json" | grep -vE "^(${DROP// /|})")
[ -n "$want" ] || stop "No images to keep found on the old system."
[ -n "$(comm -23 <(echo "$want") <(ids "$D/overlay-images/images.json"))" ] || { echo "All images you keep are already here. Nothing to do."; exit 0; }

# Removes the dropped images as the user. Several rounds, because images can build on each other.
pod() { (cd / && runuser -u "$OLDUSER" -- env HOME="/home/$OLDUSER" XDG_RUNTIME_DIR="/run/user/$(id -u "$OLDUSER")" podman "$@"); }
remove_dropped() {
  local i r left
  for r in 1 2 3 4; do
    left=0
    for i in $DROP; do pod image exists "$i" || continue; pod rmi "$i" >/dev/null 2>&1 || left=1; done
    [ $left = 0 ] && break; done
  left=""; for i in $DROP; do pod image exists "$i" && left+=" $i"; done
  [ -z "$left" ] && echo "== dropped images removed" || echo "== PROBLEM: still here:$left"
}

RS=(rsync -aHAX --numeric-ids --delete)
case $MODE in
dry) "${RS[@]}" -n --stats "$S/" "$D/" | grep -E '^Number of (files|regular)|^Total (file|transferred)' ;;
copy)
  { install -d -o "$OLDUSER" -g "$OLDUSER" -m 700 "$(dirname "$D")" "$D"
    echo "== $(date '+%F %T') copying, this takes a few minutes"
    "${RS[@]}" "$S/" "$D/" && echo "copied" || echo "PROBLEM: rsync reported errors"
    echo "== comparing contents"
    n=$("${RS[@]}" -n --checksum --itemize-changes "$S/" "$D/" | tee >(head -5 >&2) | wc -l)
    [ "$n" = 0 ] && { echo "== equal, no problems"; remove_dropped; } || echo "== PROBLEM: $n differences"
  } 2>&1 | tee "$OUT"
  [ -n "$SUDO_USER" ] && chown "$SUDO_USER": "$OUT" ;;
*) stop "Unknown mode $MODE." ;;
esac
