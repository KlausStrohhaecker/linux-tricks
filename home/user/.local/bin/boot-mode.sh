#!/bin/bash
# boot-mode.sh - switch Linux Mint between two startup looks:
#   new      all boot messages visible, solid black login screen
#   classic  Mint's boot logo, original login wallpaper
#
# Existing config files are not edited, apart from two keys in
# slick-greeter.conf (if it exists), whose old values are remembered.
#
# Self-contained, and independent of screen size and number of monitors: the
# login screen is given a plain colour, not an image.
#
# Works on systems that boot with GRUB and systemd and log in through LightDM
# with slick-greeter (the Linux Mint default). With another login screen, only
# the boot messages are switched.
set -euo pipefail
umask 022

# For dry runs only: act on a copy of the system below this directory.
ROOT=${BOOT_MODE_ROOT:-}

GRUB_DROPIN=$ROOT/etc/default/grub.d/99-boot-mode.cfg
GREETER_CONF=$ROOT/etc/lightdm/slick-greeter.conf
BLACK='#000000'
STATE=$ROOT/var/lib/boot-mode/greeter.json
BACKUPS=$ROOT/var/backups/boot-mode

usage() {
    cat <<USAGE
Usage: boot-mode.sh             choose the mode from a menu
       boot-mode.sh -m MODE     set the mode without asking
       boot-mode.sh -h          show this help

MODE (-m or --mode) is one of:
  new       show all boot messages, black login screen
  classic   Mint boot logo, original login wallpaper
  toggle    switch to the other mode
  status    only show the current mode
Changes appear at the next restart.
USAGE
}

# Ask for the mode, in the style of select-editor. Sets $target.
choose() {
    local now default reply mark1="" mark2=""
    now=$(current)
    if [ "$now" = new ]; then default=1 mark1="  <---- current"
    else default=2 mark2="  <---- current"; fi
    cat <<MENU

Current mode: $now

Select a startup mode.  To change later, run 'boot-mode.sh'.
  1. new      all boot messages, black login screen$mark1
  2. classic  Mint boot logo, original login wallpaper$mark2

MENU
    while :; do
        if ! read -r -p "Choose 1-2 [$default]: " reply; then
            echo; echo "Nothing was changed."; exit 1
        fi
        case ${reply:-$default} in
            1) target=new; break ;;
            2) target=classic; break ;;
            *) echo "Please type 1 or 2." ;;
        esac
    done
    if [ "$target" = "$now" ]; then
        echo "Keeping $now mode. Nothing was changed."; exit 0
    fi
}

current() { if [ -e "$GRUB_DROPIN" ]; then echo new; else echo classic; fi; }

need_root() {
    [ -n "$ROOT" ] || [ "$(id -u)" -eq 0 ] || exec sudo -- "$(readlink -f "$0")" "$@"
}

run_update_grub() {
    if [ -n "$ROOT" ]; then echo "(dry run: update-grub skipped)"; else update-grub; fi
}

# Stop before changing anything if this system boots in a different way.
check_system() {
    local problem=
    [ -f "$ROOT/etc/default/grub" ] || problem="no /etc/default/grub (GRUB is not the boot loader?)"
    command -v update-grub >/dev/null || problem="update-grub not found"
    command -v python3 >/dev/null || problem="python3 not found"
    [ -d /run/systemd/system ] || problem="systemd is not running"
    if [ -n "$problem" ]; then
        echo "This system is not supported: $problem. Nothing was changed." >&2
        exit 1
    fi
}

has_slick_greeter() { command -v slick-greeter >/dev/null; }

# One-time safety copy of everything involved, made before the first change.
backup() {
    compgen -G "$BACKUPS/original-*.tar.gz" >/dev/null && return
    mkdir -p "$BACKUPS"; chmod 700 "$BACKUPS"
    local file paths=() p
    file=$BACKUPS/original-$(date +%Y%m%d-%H%M%S).tar.gz
    for p in etc/default/grub etc/default/grub.d etc/lightdm boot/grub/grub.cfg; do
        if [ -e "$ROOT/$p" ]; then paths+=("$p"); fi
    done
    tar -czf "$file.tmp" -C "${ROOT:-/}" "${paths[@]}"
    mv "$file.tmp" "$file"
    echo "Backup saved: $file"
}

greeter() {   # greeter black|restore
    python3 -I - "$1" "$GREETER_CONF" "$STATE" "$BLACK" <<'PY'
import configparser, json, os, sys
action, conf, state, black = sys.argv[1:]
KEYS = {"background": black, "draw-user-backgrounds": "false"}

def write(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".tmp", "wb") as f:
        f.write(data)
    os.replace(path + ".tmp", path)

cp = configparser.ConfigParser(interpolation=None, strict=False)
cp.optionxform = str
cp.read(conf)
if not cp.has_section("Greeter"):
    cp.add_section("Greeter")
g = cp["Greeter"]

if action == "black":
    if not os.path.exists(state):       # never overwrite the true originals
        write(state, json.dumps({k: g.get(k) for k in KEYS}).encode())
    g.update(KEYS)
elif os.path.exists(state):
    with open(state) as f:
        old = json.load(f)
    for k, ours in KEYS.items():
        if g.get(k) != ours:            # changed by the user since: keep it
            continue
        if old.get(k) is None:
            g.pop(k, None)
        else:
            g[k] = old[k]
else:
    sys.exit(0)

if any(cp[s] for s in cp.sections()):
    with open(conf + ".tmp", "w") as f:
        cp.write(f, space_around_delimiters=False)
    os.replace(conf + ".tmp", conf)
elif os.path.exists(conf):
    os.remove(conf)
if action == "restore":
    os.remove(state)
PY
}

go_new() {
    backup
    mkdir -p "$(dirname "$GRUB_DROPIN")"
    cat > "$GRUB_DROPIN" <<'CFG'
# Created by boot-mode.sh. Remove with: boot-mode.sh -m classic
# Drops "quiet" and "splash" and keeps every other kernel option.
_bm_opts=""
for _bm_w in $GRUB_CMDLINE_LINUX_DEFAULT; do
    case "$_bm_w" in
        quiet|splash) ;;
        *) _bm_opts="$_bm_opts$_bm_w " ;;
    esac
done
GRUB_CMDLINE_LINUX_DEFAULT="${_bm_opts}systemd.show_status=1"
CFG
    if ! run_update_grub; then
        rm -f "$GRUB_DROPIN"
        echo "update-grub failed; boot settings were put back, nothing else changed." >&2
        exit 1
    fi
    if has_slick_greeter; then
        greeter black
    else
        echo "slick-greeter is not installed: login screen left as it is." >&2
    fi
}

go_classic() {
    greeter restore
    if [ -e "$GRUB_DROPIN" ]; then
        mv "$GRUB_DROPIN" "$GRUB_DROPIN.off"      # .off is not read by GRUB
        if ! run_update_grub; then
            mv "$GRUB_DROPIN.off" "$GRUB_DROPIN"
            echo "update-grub failed; boot messages are still in new mode." >&2
            exit 1
        fi
        rm -f "$GRUB_DROPIN.off"
    fi
}

case ${1:-} in
    "") [ $# -eq 0 ] || { usage >&2; exit 2; }
        choose ;;
    -m|--mode) [ $# -eq 2 ] || { usage >&2; exit 2; }
        target=$2 ;;
    --mode=*) [ $# -eq 1 ] || { usage >&2; exit 2; }
        target=${1#--mode=} ;;
    -h|--help) usage; exit ;;
    *) usage >&2; exit 2 ;;
esac
case $target in
    status) echo "Current mode: $(current)"; exit ;;
    toggle) if [ "$(current)" = new ]; then target=classic; else target=new; fi ;;
    new|classic) ;;
    *) echo "Unknown mode: $target" >&2; usage >&2; exit 2 ;;
esac
need_root -m "$target"
check_system
"go_$target"
echo "Mode is now: $(current). Restart to see it."
