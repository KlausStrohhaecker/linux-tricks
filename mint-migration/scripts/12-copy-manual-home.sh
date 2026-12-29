#!/bin/bash
# Phase 4: manually installed programs, the part in the home folder. No sudo needed.
#   bash 12-copy-manual-home.sh          dry run, changes nothing
#   bash 12-copy-manual-home.sh copy     copies
#   bash 12-copy-manual-home.sh verify   compares contents
# Optional second word: only paths matching it. Safe to run more than once.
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
  for p in stm32cubeide STM32CubeMX freecad FoxitReader java; do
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

# files FOLDER NAME...   single files or links from one folder
files() {
  local p=$1 f n=0 over=0 diff=0; shift
  [[ $p =~ $ONLY ]] || return
  for f in "$@"; do
    [ -e "$S/$p/$f" ] || [ -L "$S/$p/$f" ] || { echo "PROBLEM $p/$f: missing on the old system"; bad=1; continue; }
    n=$((n+1))
    case $MODE in
    dry) [ -e "$D/$p/$f" ] && over=$((over+1)) ;;
    copy) mkdir -p "$D/$p"; rsync -aHAX "$S/$p/$f" "$D/$p/" || { echo "PROBLEM $p/$f"; bad=1; } ;;
    verify) [ -z "$(rsync -aHAXn --checksum --itemize-changes "$S/$p/$f" "$D/$p/")" ] || { echo "DIFFERS $p/$f"; bad=1; } ;;
    esac; done
  echo "$p: $n single files$([ "$MODE" = dry ] && echo ", overwrites: $over")"
}

item .stm32cubeide '/.jxbrowser-*/Profile/*/Singleton*'
item .eclipse
item STM32CubeIDE
item .stm32cubemx
item STM32Cube
item REW
item opt '/FreeCAD_1.1.1-*'
item .config/FreeCAD
item .local/share/FreeCAD
item ".config/Foxit Software"
item ".local/share/Foxit Software"
item .local/share/solidcraft
item .config/FreeFileSync
item ".java/.userPrefs/room eq wizard"
files .local/bin FoxitReader solidcraft solidcraft-cli apply-en_DE-locale.sh fix-network-powersave.sh \
  flatpak-nvidia-cleanup.sh frame-all.sh git-find-file.sh install-en_DE-locale.sh nextcloud-quiet \
  pdf-links-to-brave.sh reframe.sh restore-clipboard.sh window-name.sh
files .local/share/applications FoxitReader.desktop install4j_1mksyyu-roomeqwizard.desktop \
  io.tangencylabs.solidcraft.desktop io.tangencylabs.solidcraft.workshop-links.desktop \
  stm32cubeide_project_importer.desktop userapp-STM32CubeMX-HYOF03.desktop \
  userapp-solidcraft-DSXP03.desktop
mapfile -t ICONS < <(cd "$S/.local/share" && find icons/hicolor mime/packages -type f \( -iname '*solidcraft*' -o -iname 'FoxitReader.*' \))
for i in "${ICONS[@]}"; do files ".local/share/$(dirname "$i")" "$(basename "$i")" >> "$LOG.icons"; done
grep -E 'PROBLEM|DIFFERS' "$LOG.icons" 2>/dev/null; rm -f "$LOG.icons"; echo "launcher icons and file types: ${#ICONS[@]} files"
if [ "$MODE" = copy ]; then
  update-desktop-database -q "$D/.local/share/applications"; update-mime-database "$D/.local/share/mime"
  gtk-update-icon-cache -qtf "$D/.local/share/icons/hicolor"
fi
[ $bad = 0 ] && echo "== $MODE: no problems" || { echo "== $MODE: PROBLEMS, see above"; exit 1; }
