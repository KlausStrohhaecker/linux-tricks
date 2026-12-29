#!/bin/bash
# Changes made after the first migration (2026-12-29): menu entries, FreeCAD as default for .FCStd,
# icon restore script, window theme, Qt Creator compiler, launcher and settings of the Windows VM.
#   bash 22-later-changes.sh          shows what would change
#   bash 22-later-changes.sh copy     changes it
# No sudo. Script 19 starts it at its end. Safe to run more than once: what is right stays as it is.
# The files it installs are in the folder "files" next to this script.
OLD=/mnt/old            # old system, must be mounted read-only
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
THEMES=Daloa            # window themes from ~/DevLocal/linux-tricks (Kokodi: not wanted)
VM=w11vm-from-native-w11-disk
QT_OLD='{4092d681-b4c7-42c3-add4-b73312f0fc70}'    # Qt Creator, C compiler gcc-13
QT_NEW='{9ad72623-c39c-4530-8bc6-be6a5bce9078}'    # /usr/bin/x86_64-linux-gnu-gcc
MODE="${1:-dry}"
S="$OLD/home/$OLDUSER"; D="${TARGET:-/home/$OLDUSER}"      # TARGET is for tests only
F="$(cd "$(dirname "$0")" && pwd)/files"

stop() { echo "$1 Stopping."; exit 1; }
RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || stop "This is Mint $RELEASE, not $MINT."
[ "$(id -un)" = "$OLDUSER" ] || stop "Please run as $OLDUSER, without sudo."
findmnt -no OPTIONS "$OLD" | tr , '\n' | grep -qx ro || stop "$OLD is not mounted read-only."
[[ $MODE = dry || $MODE = copy ]] || stop "Unknown mode $MODE."
bad=0; changed=0
problem() { echo "PROBLEM  $1"; bad=1; }
# todo TEXT: reports a change; true if it should really be made
todo() { changed=$((changed+1)); [ "$MODE" = copy ] && echo "changed  $1" || { echo "would change  $1"; false; }; }
# put SOURCE TARGET MODE
put() {
  cmp -s "$1" "$2" && [ "$(stat -c %a "$2")" = "$3" ] && return
  todo "${2#"$D/"}" || return
  mkdir -p "$(dirname "$2")" && install -m "$3" "$1" "$2" || problem "$2"
}

# 1. Menu entries and file type
A="$D/.local/share/applications"
for f in "$F"/applications/*.desktop; do put "$f" "$A/$(basename "$f")" 664; done
put "$F/mime/freecad.xml" "$D/.local/share/mime/packages/freecad.xml" 664
put "$F/Windows 11 (real disk).desktop" "$D/Desktop/Windows 11 (real disk).desktop" 755

# 2. File associations: FreeCAD 1.1.3 instead of the old launchers, text files open in xed
M="$D/.config/mimeapps.list"
if [ -f "$M" ]; then
  T=$(mktemp)
  python3 -I - "$M" > "$T" <<'PY' || problem "file associations"
import sys
FC = 'application/x-extension-fcstd'
out, sec, seen = [], '', set()
def close():
    if sec in ('[Default Applications]', '[Added Associations]') and sec not in seen:
        seen.add(sec)
        at = len(out)
        while at and not out[at-1].strip(): at -= 1
        out.insert(at, FC + '=freecad.desktop' + (';' if 'Added' in sec else ''))
for l in open(sys.argv[1]).read().splitlines():
    if l.startswith('['): close(); sec = l.strip()
    elif '=' in l:
        k, v = l.split('=', 1)
        ids = []
        for i in v.split(';'):
            if i.startswith('userapp-freecad-'): i = 'freecad.desktop'
            if i and i != 'freecad_freecad.desktop' and i not in ids: ids.append(i)
        if k == 'text/plain' and sec == '[Default Applications]' and ids == ['userapp-solidcraft-DSXP03.desktop']:
            ids = ['userapp-xed-K7LYE3.desktop']
        if k == FC: seen.add(sec)
        if not ids: continue
        l = k + '=' + ';'.join(ids) + (';' if v.endswith(';') else '')
    out.append(l)
close()
print('\n'.join(out))
PY
  if [ -s "$T" ] && ! cmp -s "$T" "$M"; then todo "file associations" && { cat "$T" > "$M" || problem "$M"; }; fi
  rm -f "$T"
else echo "note     $M is missing, run script 19 first"; fi

# 3. Desktop icons: script for Xfce 4.20; a layout saved on this system stays
put "$F/restore-icons.sh" "$D/.config/xfce4/desktop-bak/restore-icons.sh" 755
Y="$D/.config/xfce4/desktop-bak/icons.screen0.yaml"
[ -s "$Y" ] || put "$F/icons.screen0.yaml" "$Y" 664

# 4. Window theme: images from the system, colors from the repo
for t in $THEMES; do
  R="$D/DevLocal/linux-tricks/home/user/.themes/$t/xfwm4/themerc"; P="$D/.themes/$t/xfwm4"
  [ -f "$R" ] && [ -d "/usr/share/themes/$t/xfwm4" ] || { problem "theme $t: run scripts 03 and 10 first"; continue; }
  [ -e "$P/themerc" ] && continue
  todo "window theme $t" || continue
  mkdir -p "$D/.themes/$t" && cp -a "/usr/share/themes/$t/xfwm4" "$D/.themes/$t/" && cp "$R" "$P/themerc" || problem "theme $t"
done

# 5. Qt Creator: C compiler of the kits
Q="$D/.config/QtProject/qtcreator"
if grep -qsF "$QT_OLD" "$Q/profiles.xml"; then
  if ! grep -qsF "$QT_NEW" "$Q/toolchains.xml"; then problem "Qt Creator: the new compiler is not in toolchains.xml"
  elif [ -z "$TARGET" ] && pgrep -u "$OLDUSER" -x qtcreator >/dev/null; then problem "Please close Qt Creator, then run this again"
  elif todo "Qt Creator kits: C compiler"; then sed -i "s/$QT_OLD/$QT_NEW/" "$Q/profiles.xml" || problem "Qt Creator"; fi
fi

# 6. VM for the real Windows disk. Never copies win11vm*.vmdk, script 21 makes them new.
put "$F/start-w11-disk" "$D/.local/bin/start-w11-disk" 755
V="VirtualBox VMs/$VM"
if [ ! -e "$D/$V/$VM.vbox" ] && todo "settings of the VM $VM"; then
  mkdir -p "$D/$V" && cp -p "$S/$V/$VM.vbox" "$S/$V/$VM.nvram" "$D/$V/" || problem "settings of the VM"; fi
if [ -n "$TARGET" ]; then echo "note     test: VirtualBox itself is not touched"
elif [ ! -e "$D/win11vm.vmdk" ]; then echo "note     $VM: run script 21, then this script again"
else
  I=$(VBoxManage showvminfo "$VM" --machinereadable 2>/dev/null)
  if [ -z "$I" ]; then problem "$VM is not known to VirtualBox (run script 16)"
  else
    want=()
    grep -q '^nested-hw-virt="off"' <<<"$I" || want+=(--nested-hw-virt off)
    grep -q '^monitorcount=1$' <<<"$I" || want+=(--monitorcount 1)
    X=()
    for kv in CustomVideoMode1=3640x1967x32 VBoxInternal2/EfiGraphicsResolution=3640x1967; do
      [ "$(VBoxManage getextradata "$VM" "${kv%%=*}")" = "Value: ${kv#*=}" ] || X+=("$kv"); done
    # Window position only together with the others, later VirtualBox keeps it itself
    [ ${#X[@]} = 0 ] || X+=(GUI/LastNormalWindowPosition=1484,143,3120,1730 GUI/LastNormalWindowPosition1= GUI/LastGuestSizeHint1=)
    if [ ${#want[@]} != 0 ] || [ ${#X[@]} != 0 ]; then
      if ! grep -qE '^VMState="(poweroff|aborted)"' <<<"$I"; then problem "$VM is not shut down"
      elif todo "VM settings: ${want[*]} ${X[*]}"; then
        [ ${#want[@]} = 0 ] || VBoxManage modifyvm "$VM" "${want[@]}" || problem "VM settings"
        for kv in "${X[@]}"; do VBoxManage setextradata "$VM" "${kv%%=*}" "${kv#*=}" || problem "VM setting $kv"; done
      fi; fi; fi; fi

if [ "$MODE" = copy ] && [ $changed != 0 ]; then
  update-desktop-database -q "$A"; update-mime-database "$D/.local/share/mime"; fi
[ $bad = 0 ] && echo "== $MODE: $changed changes, no problems" || { echo "== $MODE: PROBLEMS, see above"; exit 1; }
