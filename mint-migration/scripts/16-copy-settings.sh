#!/bin/bash
# Phase 4: program settings, the part that can be copied while you are logged in. No sudo needed.
#   bash 16-copy-settings.sh          dry run, changes nothing
#   bash 16-copy-settings.sh copy     copies
#   bash 16-copy-settings.sh verify   compares contents
# Optional second word: only paths matching it. Safe to run more than once.
# Copied later, while logged out: Xfce, dconf, GTK, menus, keyrings, locale files.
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
  for p in brave firefox firefox-bin github-desktop nextcloud protonvpn-app VirtualBox VirtualBoxVM VBoxSVC qtcreator inkscape okular soffice.bin proton-authenti notepadqq-bin; do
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

B=".config/BraveSoftware"
item $B '/Brave-Browser/Singleton*' '/Brave-Browser/Default/Service Worker/CacheStorage' '/Brave-Browser/Default/Service Worker/ScriptCache' \
  '/Brave-Browser/component_crx_cache' '/Brave-Browser/extensions_crx_cache'
item ".config/GitHub Desktop"
item .config/me.proton.authenticator
item .local/share/me.proton.authenticator
item .config/Proton
item .config/protonvpn
item .config/Nextcloud '/logs'
item .local/share/Nextcloud
item .config/VirtualBox '/*.log*'
item .config/QtProject
item .local/share/QodeAssist
item .local/share/data/QtProject
item .local/share/kicad
item .config/inkscape
item .local/share/okular
item .config/libreoffice
item .config/Notepadqq
item .local/share/Notepadqq
item .config/qalculate
item .local/share/qalculate
item .config/galculator
item .config/atril
item .config/tilde
item .config/mc
item .local/share/mc
item .config/htop
item .config/clangd
item .config/xed
item .config/celluloid
item .config/xviewer
item .local/share/xreader
item .stmcube
item .var/app/com.github.marktext.marktext '/cache'
item .var/app/com.thincast.client '/cache'
item .ssh
item .gnupg
files .config okularrc okularpartrc kfindrc pavucontrol.ini QtProject.conf
files . .bashrc .profile .gitconfig .hardinfo .selected_editor

# Firefox: Mint 27 keeps profiles in a new place. The old profile is copied there and made
# the default. The new, nearly empty profile stays, but is no longer used.
FO=.mozilla/firefox; FN=.config/mozilla/firefox; FP=mae7k75l.default-release
if [[ $FO =~ $ONLY ]]; then
  FX=(--exclude=/lock --exclude=/.parentlock --exclude=/startupCache)
  case $MODE in
  dry) rsync -aHAXn --stats "${FX[@]}" "$S/$FO/$FP/" "$D/$FN/$FP/" | awk '/regular files transferred/{f=$NF} /Total transferred/{gsub(",","",$5);printf "Firefox profile: %s files, %.1f MB, overwrites: 0\n",f,$5/1e6}' ;;
  copy)
    if rsync -aHAX "${FX[@]}" "$S/$FO/$FP/" "$D/$FN/$FP/"; then
      new=$(sed -n '/^\[Install/,/^$/s/^Default=//p' "$D/$FN/profiles.ini" | head -1)
      [ -n "$new" ] && [ "$new" != "$FP" ] && sed -i "s/$new/$FP/" "$D/$FN/profiles.ini" "$D/$FN/installs.ini"
      echo "copied  Firefox profile"
    else echo "PROBLEM Firefox profile"; bad=1; fi ;;
  verify)
    [ -z "$(rsync -aHAXn --checksum --itemize-changes "${FX[@]}" "$S/$FO/$FP/" "$D/$FN/$FP/")" ] && grep -q "$FP" "$D/$FN/installs.ini" \
      && echo "equal   Firefox profile" || { echo "DIFFERS Firefox profile"; bad=1; } ;;
  esac
fi

# Terminal history: old lines first, then the new ones; done only once.
if [[ .bash_history =~ $ONLY ]]; then
  O="$S/.bash_history"; N="$D/.bash_history"; n=$(stat -c %s "$O")
  if cmp -s -n "$n" "$O" "$N"; then echo "terminal history: already merged"
  elif [ "$MODE" = copy ]; then cat "$O" "$N" > "$N.tmp" && chmod 600 "$N.tmp" && mv "$N.tmp" "$N" && echo "merged  terminal history"
  elif [ "$MODE" = dry ]; then echo "terminal history: $(wc -l < "$O") old lines go before $(wc -l < "$N") new ones"
  else echo "DIFFERS terminal history"; bad=1; fi
fi
[ $bad = 0 ] && echo "== $MODE: no problems" || { echo "== $MODE: PROBLEMS, see above"; exit 1; }
