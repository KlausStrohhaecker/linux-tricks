#!/bin/bash
# Phase 4: personal files (mail, documents, downloads, Wine, Windows VM). No sudo needed.
#   bash 11-copy-personal.sh          dry run, changes nothing
#   bash 11-copy-personal.sh copy     copies
#   bash 11-copy-personal.sh verify   compares contents
# Optional second word: only paths matching it, e.g. "copy Documents"
# Safe to run more than once. Deletes nothing on the new system.
OLD=/mnt/old            # old system, must be mounted read-only
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
MODE="${1:-dry}"
ONLY="${2:-.}"

RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || { echo "This is Mint $RELEASE, not $MINT. Stopping."; exit 1; }
[ "$(id -un)" = "$OLDUSER" ] || { echo "Please run as $OLDUSER, without sudo."; exit 1; }
findmnt -no OPTIONS "$OLD" | tr , '\n' | grep -qx ro || { echo "$OLD is not mounted read-only. Stopping."; exit 1; }
# Lock: after the migration the new system holds newer files than the old one.
if [ "$MODE" = copy ] && [ -e "$HOME/.config/mint-migration-done" ] && [ "$FORCE" != 1 ]; then
  echo "This system is already migrated. Copying again would overwrite newer files with old ones."
  echo "If you really want that:  FORCE=1 bash $(basename "$0") $*"; exit 1; fi
if [ "$MODE" = copy ]; then
  for p in thunderbird nextcloud wineserver VirtualBoxVM; do
    pgrep -u "$OLDUSER" -x "$p" >/dev/null && { echo "Please close $p first."; exit 1; }; done
fi
S="$OLD/home/$OLDUSER"; D="/home/$OLDUSER"
LOG=$(mktemp); trap 'rm -f "$LOG"' EXIT
bad=0

# item PATH [exclude pattern, "/" = inside PATH]...    PATH may be a folder or a link
item() {
  local p=$1 ex=() e src dst; shift
  [[ $p =~ $ONLY ]] || return
  for e in "$@"; do
    compgen -G "$(sed 's/ /\\ /g' <<<"$S/$p$e")" >/dev/null || echo "note    $p: nothing matches left-out $e"
    ex+=(--exclude="$e"); done
  if [ -L "$S/$p" ]; then src="$S/$p"; dst="$D/$p"
  elif [ -d "$S/$p" ]; then src="$S/$p/"; dst="$D/$p/"
  else echo "PROBLEM $p: missing on the old system"; bad=1; return; fi
  case $MODE in
  dry)
    rsync -aHAXn --stats --itemize-changes "${ex[@]}" "$src" "$dst" > "$LOG" 2>&1 || { echo "PROBLEM $p"; tail -3 "$LOG"; bad=1; }
    printf '%-36s %8s files %9s MB  overwrites: %s\n' "$p" \
      "$(sed -n 's/^Number of regular files transferred: //p' "$LOG")" \
      "$(sed -n 's/^Total transferred file size: \([0-9,]*\).*/\1/p' "$LOG" | tr -d , | awk '{printf "%.1f",$1/1e6}')" \
      "$(grep -E '^>f' "$LOG" | grep -vcE '^>f\+\+\+')" ;;
  copy)
    [ -L "$S/$p" ] || mkdir -p "$D/$p"
    if rsync -aHAX --sparse "${ex[@]}" "$src" "$dst"; then echo "copied  $p"; else echo "PROBLEM $p"; bad=1; fi ;;
  verify)
    if rsync -aHAXn --checksum --itemize-changes "${ex[@]}" "$src" "$dst" > "$LOG" 2>&1 && [ ! -s "$LOG" ]; then echo "equal   $p"
    else echo "DIFFERS $p ($(wc -l < "$LOG") lines)"; head -5 "$LOG"; bad=1; fi ;;
  *) echo "Unknown mode $MODE"; exit 1 ;;
  esac
}

item .thunderbird '/*/lock' '/*/.parentlock'
item "VirtualBox VMs/w11-small-in-linux"
item Downloads '/Adobe Photoshop 5.5' '/Adobe Photoshop 5.5.7z' '/stm32cubemx-lin-*' '/qtcreator-linux-*' \
  '/balena-etcher_*' '/Nextcloud.Talk-*' '/jlcone-*' '/flameshot-*' '/scrcpy-*' '/REW_*_beta_74-*' '/REW_*_beta_103-*' \
  '/LTspice64.msi' '/PhotoGIMP.zip'
item winedotnet
item .wine
item Nextcloud
item Documents '/KiCad/ks-kicad-libraries' '/LTspice'      # LTspice: copied with the repos
# Desktop: only the icons still wanted (2026-12-29). The others have menu entries now, see script 22.
DESK=("Mount W11.desktop" "UnMount W11.desktop" Stunden.desktop w11-mini.desktop "ksl@CM4|5.rdp" ksl@NUC.rdp)
no=()
while IFS= read -r f; do
  for k in "${DESK[@]}"; do [ "$f" = "$k" ] && continue 2; done
  no+=("/$f"); done < <(ls -A "$S/Desktop")
item Desktop "${no[@]}"
item Pictures
item R
[ $bad = 0 ] && echo "== $MODE: no problems" || { echo "== $MODE: PROBLEMS, see above"; exit 1; }
