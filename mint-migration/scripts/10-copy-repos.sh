#!/bin/bash
# Phase 4: git repos and the folders in ~/DevLocal. No sudo needed.
#   bash 10-copy-repos.sh          dry run, changes nothing
#   bash 10-copy-repos.sh copy     copies
#   bash 10-copy-repos.sh verify   compares contents and git state
# Safe to run more than once. Deletes nothing on the new system.
OLD=/mnt/old            # old system, must be mounted read-only
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
MODE="${1:-dry}"
ONLY="${2:-.}"           # optional: only paths matching this pattern

RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || { echo "This is Mint $RELEASE, not $MINT. Stopping."; exit 1; }
[ "$(id -un)" = "$OLDUSER" ] || { echo "Please run as $OLDUSER, without sudo."; exit 1; }
findmnt -no OPTIONS "$OLD" | tr , '\n' | grep -qx ro || { echo "$OLD is not mounted read-only. Stopping."; exit 1; }
# Lock: after the migration the new system holds newer files than the old one.
if [ "$MODE" = copy ] && [ -e "$HOME/.config/mint-migration-done" ] && [ "$FORCE" != 1 ]; then
  echo "This system is already migrated. Copying again would overwrite newer files with old ones."
  echo "If you really want that:  FORCE=1 bash $(basename "$0") $*"; exit 1; fi
S="$OLD/home/$OLDUSER"; D="/home/$OLDUSER"
export GIT_OPTIONAL_LOCKS=0
LOG=$(mktemp); trap 'rm -f "$LOG"' EXIT
bad=0

# item PATH [left-out folder, relative to PATH]...    "folder/*" leaves out the contents, "+file" keeps a file in it
item() {
  local p=$1 ex=() e a b; shift
  [[ $p =~ $ONLY ]] || return
  for e in "$@"; do
    case $e in
    +*) [ -f "$S/$p/${e#+}" ] || { echo "PROBLEM $p: file ${e#+} not found"; bad=1; }
        ex+=(--include="/${e#+}"); continue ;;
    *'/*') [ -d "$S/$p/${e%/*}" ] || { echo "PROBLEM $p: folder ${e%/*} not found"; bad=1; }
        ex+=(--exclude="/$e"); continue ;; esac
    [ -d "$S/$p/$e" ] || { echo "PROBLEM $p: left-out folder $e not found"; bad=1; }
    ex+=(--exclude="/$e/"); done
  [ -d "$S/$p" ] || { echo "PROBLEM $p: missing on the old system"; bad=1; return; }
  case $MODE in
  dry)
    rsync -aHAXn --stats --itemize-changes "${ex[@]}" "$S/$p/" "$D/$p/" > "$LOG" 2>&1 || { echo "PROBLEM $p"; tail -3 "$LOG"; bad=1; }
    printf '%-42s %8s files %8s MB  overwrites: %s\n' "$p" \
      "$(sed -n 's/^Number of regular files transferred: //p' "$LOG")" \
      "$(sed -n 's/^Total transferred file size: \([0-9,]*\).*/\1/p' "$LOG" | tr -d , | awk '{printf "%.1f",$1/1e6}')" \
      "$(grep -E '^>f' "$LOG" | grep -vcE '^>f\+\+\+')" ;;
  copy)
    mkdir -p "$D/$p"
    if rsync -aHAX "${ex[@]}" "$S/$p/" "$D/$p/"; then echo "copied  $p"; else echo "PROBLEM $p"; bad=1; fi ;;
  verify)
    if rsync -aHAXn --checksum --itemize-changes "${ex[@]}" "$S/$p/" "$D/$p/" > "$LOG" 2>&1 && [ ! -s "$LOG" ]; then a="contents equal"
    else a="CONTENTS DIFFER ($(wc -l < "$LOG") lines)"; bad=1; fi
    b="no git repo"
    if [ -e "$S/$p/.git" ]; then
      if diff <(state "$S/$p") <(state "$D/$p") > "$LOG" 2>&1; then b="git state equal"; else b="GIT STATE DIFFERS"; bad=1; fi; fi
    printf '%-42s %s, %s\n' "$p" "$a" "$b" ;;
  *) echo "Unknown mode $MODE"; exit 1 ;;
  esac
}
state() { git -C "$1" status --porcelain=v2 --branch 2>&1 | sed "s#$1##g"; git -C "$1" stash list; git -C "$1" for-each-ref; git -C "$1" submodule status --recursive 2>&1 | sed "s#$1##g"; }

R=DevLocal
F=package/stm-firmware
item $R/C15-stm-firmware build $F/build $(cd "$S/$R/C15-stm-firmware" && find . -type d \( -path '*/host-tools/test-erps/build' -o -path '*/ehc-midi-1a/tests/testehc/build' \) -prune -printf '%P\n')
item $R/nl_artefakt artefakt_firmware/Debug
item $R/C15-stm-firmware-kstr-work $F/build $F/erp-control-proto/cubemx/Debug $F/erp-control-proto/cubemx/Release \
     $F/keybed-scanner-classic-proto/cubemx/Release $F/host-tools/print-encoded-messages/build
item $R/C25-hardware
item $R/C15
item $R/C15-tmp
item $R/nonlinear_c25_pcbs
item $R/C25-production
item $R/abx-box
item $R/kicad-libs
item $R/mech-libs
item $R/scales build
item $R/audio roundtrip-latency/build
item $R/linux-tricks
# Left out: old gcc-13 build folders cleared on 2026-12-29 (builds/echo, nllib, p3-hal and this one)
item $R/kstr +audio/build/Desktop-Debug/mtone.dbl 'audio/build/Desktop-Debug/*'
for b in adcTest foo nl-usb-host stm32-adc-test; do item $R/builds/$b; done
item Documents/LTspice
item .config/kicad/10.0
[ $bad = 0 ] && echo "== $MODE: no problems" || { echo "== $MODE: PROBLEMS, see above"; exit 1; }
