#!/bin/bash
# boot-mode.sh - switch Linux Mint between three startup looks:
#   new      all boot messages visible, solid black login screen
#   overlay  all boot messages visible, login prompt drawn on top of them
#   classic  Mint's boot logo, original login wallpaper
#
# Existing config files are not edited, apart from two keys in
# slick-greeter.conf (if it exists), whose old values are remembered.
#
# Self-contained, and independent of screen size and number of monitors: the
# login screen is given a plain colour, not an image. For overlay mode, a small
# helper (written by this script) takes a picture of the text console right
# before the graphical display starts, because starting it wipes the console.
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
SHOT=/run/boot-mode/console.png
HELPER=/usr/local/lib/boot-mode/capture-console
UNIT_DROPIN=$ROOT/etc/systemd/system/lightdm.service.d/boot-mode.conf
STATE=$ROOT/var/lib/boot-mode/greeter.json
BACKUPS=$ROOT/var/backups/boot-mode

usage() {
    cat <<USAGE
Usage: boot-mode.sh             choose the mode from a menu
       boot-mode.sh -m MODE     set the mode without asking
       boot-mode.sh -h          show this help

MODE (-m or --mode) is one of:
  new       show all boot messages, black login screen
  overlay   show all boot messages, login prompt drawn on top of them
  classic   Mint boot logo, original login wallpaper
  toggle    from classic to new, or from new/overlay to classic
  status    only show the current mode
Changes appear at the next restart.
USAGE
}

# Ask for the mode, in the style of select-editor. Sets $target.
choose() {
    local now default reply mark=("" "" "" "")
    now=$(current)
    case $now in new) default=1 ;; overlay) default=2 ;; *) default=3 ;; esac
    mark[default]="  <---- current"
    cat <<MENU

Current mode: $now

Select a startup mode.  To change later, run 'boot-mode.sh'.
  1. new      all boot messages, black login screen${mark[1]}
  2. overlay  all boot messages, login prompt drawn on top of them${mark[2]}
  3. classic  Mint boot logo, original login wallpaper${mark[3]}

MENU
    while :; do
        if ! read -r -p "Choose 1-3 [$default]: " reply; then
            echo; echo "Nothing was changed."; exit 1
        fi
        case ${reply:-$default} in
            1) target=new; break ;;
            2) target=overlay; break ;;
            3) target=classic; break ;;
            *) echo "Please type 1, 2 or 3." ;;
        esac
    done
    if [ "$target" = "$now" ]; then
        echo "Keeping $now mode. Nothing was changed."; exit 0
    fi
}

current() {
    if [ ! -e "$GRUB_DROPIN" ]; then echo classic
    elif [ -e "$UNIT_DROPIN" ]; then echo overlay
    else echo new; fi
}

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

greeter() {   # greeter set BACKGROUND | greeter restore
    python3 -I - "$1" "$GREETER_CONF" "$STATE" "${2:-}" "$BLACK" "$SHOT" <<'PY'
import configparser, json, os, sys
action, conf, state, background, *ours_bg = sys.argv[1:]
KEYS = {"background": background, "draw-user-backgrounds": "false"}
OURS = {"background": ours_bg, "draw-user-backgrounds": ["false"]}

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

if action == "set":
    if not os.path.exists(state):       # never overwrite the true originals
        write(state, json.dumps({k: g.get(k) for k in KEYS}).encode())
    g.update(KEYS)
elif os.path.exists(state):
    with open(state) as f:
        old = json.load(f)
    for k, ours in OURS.items():
        if g.get(k) not in ours:            # changed by the user since: keep it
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

reload_units() { if [ -z "$ROOT" ]; then systemctl daemon-reload; fi; }

capture_off() {
    if [ -e "$UNIT_DROPIN" ]; then
        rm -f "$UNIT_DROPIN"
        reload_units
    fi
    rm -f "$ROOT$HELPER" "$ROOT$SHOT"
    rmdir "$(dirname "$UNIT_DROPIN")" "$ROOT$(dirname "$HELPER")" \
          "$ROOT$(dirname "$SHOT")" 2>/dev/null || true
}

capture_on() {
    mkdir -p "$ROOT$(dirname "$HELPER")" "$(dirname "$UNIT_DROPIN")"
    cat > "$ROOT$HELPER" <<'PY'
#!/usr/bin/python3 -I
# Created by boot-mode.sh. Saves the visible text console as a PNG for the
# login screen. If that is impossible, saves a black picture instead.
# Usage: capture-console OUTPUT [--black]
import fcntl, grp, os, struct, sys, zlib

def grab():
    with open("/dev/fb0", "rb", buffering=0) as fb:
        v = struct.unpack("40I", fcntl.ioctl(fb, 0x4600, bytes(160)))
        # The kernel fills in 80 bytes; only the leading fields matter here.
        f = struct.unpack_from("@16sLIIIIHHHI", fcntl.ioctl(fb, 0x4602, bytes(128)))
        w, h, xoff, yoff, bpp = v[0], v[1], v[4], v[5], v[6]
        line = f[9]
        channels = v[8], v[11], v[14]            # bit offsets of R, G, B
        if bpp != 32 or any(c % 8 for c in channels) or not (w and h):
            raise ValueError("unsupported framebuffer format")
        data = b""
        fb.seek(yoff * line)
        while len(data) < h * line:
            part = fb.read(h * line - len(data))
            if not part:
                raise ValueError("short read")
            data += part
    rows = bytearray()
    for y in range(h):
        px = data[y * line + xoff * 4:][:w * 4]
        row = bytearray(w * 3)
        for i, c in enumerate(channels):
            row[i::3] = px[c // 8::4]
        rows += b"\0" + row
    return w, h, bytes(rows)

def png(w, h, rows):
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows, 1)) + chunk(b"IEND", b""))

out = sys.argv[1]
if os.path.exists(out):          # keep the picture taken during startup
    sys.exit(0)
image = 64, 64, bytes(64 * (64 * 3 + 1))
if "--black" not in sys.argv:
    try:
        image = grab()
    except Exception as e:
        print("capture-console: using black:", e, file=sys.stderr)
os.makedirs(os.path.dirname(out), exist_ok=True)
# Boot messages are not for every user: only root and the login screen may read.
with open(out + ".tmp", "wb", opener=lambda p, fl: os.open(p, fl, 0o600)) as f:
    f.write(png(*image))
if os.geteuid() == 0:
    os.chown(out + ".tmp", 0, grp.getgrnam("lightdm").gr_gid)
os.chmod(out + ".tmp", 0o640)
os.replace(out + ".tmp", out)
PY
    chmod 755 "$ROOT$HELPER"
    # Until the next restart there is nothing to show, so start with black.
    "$ROOT$HELPER" "$ROOT$SHOT" --black
    cat > "$UNIT_DROPIN" <<UNIT
# Created by boot-mode.sh. Remove with: boot-mode.sh -m classic
[Service]
ExecStartPre=-/usr/bin/timeout 5 $HELPER $SHOT
UNIT
    reload_units
}

messages_on() {
    local had=
    [ ! -e "$GRUB_DROPIN" ] || had=1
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
        [ -n "$had" ] || rm -f "$GRUB_DROPIN"
        echo "update-grub failed; nothing else was changed." >&2
        exit 1
    fi
}

go_new() {
    messages_on
    if has_slick_greeter; then
        greeter set "$BLACK"
    else
        echo "slick-greeter is not installed: login screen left as it is." >&2
    fi
    capture_off
}

go_overlay() {
    if ! has_slick_greeter || [ ! -e /dev/fb0 ]; then
        echo "Overlay mode needs slick-greeter and /dev/fb0. Nothing was changed." >&2
        exit 1
    fi
    messages_on
    capture_on
    greeter set "$SHOT"
}

go_classic() {
    greeter restore
    capture_off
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
    toggle) if [ "$(current)" = classic ]; then target=new; else target=classic; fi ;;
    new|overlay|classic) ;;
    *) echo "Unknown mode: $target" >&2; usage >&2; exit 2 ;;
esac
need_root -m "$target"
check_system
"go_$target"
echo "Mode is now: $(current). Restart to see it."
