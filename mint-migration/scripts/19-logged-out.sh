#!/bin/bash
# Phase 4, last copy step: desktop settings, keyring and Claude Code sessions.
# Run it from a text console (Ctrl+Alt+F3) while logged out of the desktop:
#   bash 19-logged-out.sh        No sudo. Run scripts 10-18 (and 21) before it.
# At the end it starts script 22, which adds the changes made after the first migration.
OLD=/mnt/old            # old system, must be mounted read-only
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
S="$OLD/home/$OLDUSER"; D="${TARGET:-/home/$OLDUSER}"      # TARGET is for tests only
HERE="$(cd "$(dirname "$0")" && pwd)"
stop() { echo "$1 Nothing was changed."; exit 1; }

RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || stop "This is Mint $RELEASE, not $MINT."
[ "$(id -un)" = "$OLDUSER" ] || stop "Please run as $OLDUSER, without sudo."
findmnt -no OPTIONS "$OLD" | tr , '\n' | grep -qx ro || stop "$OLD is not mounted read-only."
if [ -z "$TARGET" ]; then
  [ -e "$D/.config/mint-migration-done" ] && [ "$FORCE" != 1 ] &&
    stop "This system is already migrated, its desktop settings would go back to the old ones. If you want that: FORCE=1 bash $0"
  for p in xfce4-session claude-desktop claude; do
    pgrep -u "$OLDUSER" -x "$p" >/dev/null && stop "$p is still running. Please log out of the desktop first."; done
  for p in xfconfd dconf-service gnome-keyring-d; do pkill -u "$OLDUSER" -x "$p"; done; sleep 1
fi
bad=0
B="$D/before-migration-$(date +%F-%H%M%S)"; mkdir -m 700 "$B"
keep() { [ -e "$D/$1" ] && { mkdir -p "$B/$(dirname "$1")"; cp -a "$D/$1" "$B/$1"; }; }
cp_() { rsync -aHAX "$@" || { echo "PROBLEM: ${*: -1}"; bad=1; }; }

echo "== Desktop"
for x in .config/xfce4 .config/Thunar .config/gtk-3.0 .config/dconf .config/mimeapps.list .local/share/keyrings; do keep "$x"; done
mkdir -p "$D/.config/autostart" "$D/.local/share/icons" "$D/.local/share/applications"
cp_ "$S/.config/xfce4/" "$D/.config/xfce4/"
# The Ctrl+Ü shortcut holds a password in plain text. It goes directly from disk to disk and is
# never shown. If this system already has one (perhaps with a new password), that one stays.
K="$D/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-keyboard-shortcuts.xml"
python3 -I - "$K" "$B/${K#"$D/"}" <<'PY' || { echo "PROBLEM: Ctrl+Ü shortcut not checked"; bad=1; }
import os, sys, xml.etree.ElementTree as T
new, before = sys.argv[1:]
def find(t):
    return [(p, c) for p in t.getroot().iter('property') for c in p
            if 'udiaeresis' in (c.get('name') or '').lower()]
t = T.parse(new); here = find(t)
own = find(T.parse(before)) if os.path.exists(before) else []
if own and here:
    for (_, c), (_, o) in zip(here, own):
        c.attrib.clear(); c.attrib.update(o.attrib)
    t.write(new, encoding='UTF-8', xml_declaration=True)
os.chmod(new, 0o600)
print('Ctrl+Ü shortcut:', 'kept from this system' if own and here else 'copied from the old disk' if here else 'not found')
PY
for d in Thunar gtk-2.0 gtk-3.0 menus dconf; do cp_ "$S/.config/$d/" "$D/.config/$d/"; done
cp_ --exclude='/dropbox.desktop' --exclude='/org.keepassxc.*' --exclude='/xscreensaver*' "$S/.config/autostart/" "$D/.config/autostart/"
cp_ "$S/.config/mimeapps.list" "$D/.config/"
for d in xfce4 desktop-directories icons applications/wine; do mkdir -p "$D/.local/share/$d"; cp_ "$S/.local/share/$d/" "$D/.local/share/$d/"; done
cp_ --ignore-existing "$S/.local/share/applications/"{defaults.list,menulibre-kfind.desktop,userapp-xed-K7LYE3.desktop,claude-code-url-handler.desktop} "$D/.local/share/applications/"
cp_ "$S/.gtkrc-2.0" "$S/.gtkrc-xfce" "$D/"
if locale -a | grep -qi '^en_DE\.utf-\?8$'; then cp_ "$S/.xsessionrc" "$S/.pam_environment" "$D/"
else echo "note: en_DE is missing, .xsessionrc and .pam_environment not copied (run 18-locale.sh, then this again)"; again=1; fi

echo "== Keyring"
mkdir -p -m 700 "$D/.local/share/keyrings"
cp_ "$S/.local/share/keyrings/" "$D/.local/share/keyrings/"

echo "== Claude Code"
C=.config/Claude
for x in .claude.json $C/claude_desktop_config.json $C/ccd-session-presets.json $C/ssh_configs.json $C/claude-code-sessions; do keep "$x"; done
for d in .claude/projects .claude/file-history $C/scratch-workspaces; do mkdir -p "$D/$d"; cp_ --ignore-existing "$S/$d/" "$D/$d/"; done
mkdir -p "$D/$C/claude-code-sessions"
cp_ --ignore-existing --include='*/' --include='local_*.json' --exclude='*' "$S/$C/claude-code-sessions/" "$D/$C/claude-code-sessions/"
cp_ --ignore-existing "$S/$C/ssh_configs.json" "$D/$C/"
cp_ --ignore-existing "$S/.claude/settings.json" "$S/.claude/history.jsonl" "$D/.claude/"
python3 -I "$HERE/19-merge-claude.py" "$S" "$D" || { echo "PROBLEM: Claude settings not merged"; bad=1; }
echo "conversations: $(find "$S/.claude/projects" -name '*.jsonl' | wc -l) old, $(find "$D/.claude/projects" -name '*.jsonl' | wc -l) now here"
echo "sessions in the app list: $(find "$D/$C/claude-code-sessions" -name 'local_*.json' | wc -l)"

echo "== Later changes (script 22)"
TARGET="$TARGET" bash "$HERE/22-later-changes.sh" copy || bad=1

[ $bad = 0 ] && [ -z "$again$TARGET" ] && date +%F > "$D/.config/mint-migration-done"
echo; echo "The previous settings are in $B"
[ $bad = 0 ] && echo "== no problems. Type exit, press Ctrl+Alt+F7 (or F1) and log in." || echo "== PROBLEMS, see above"
