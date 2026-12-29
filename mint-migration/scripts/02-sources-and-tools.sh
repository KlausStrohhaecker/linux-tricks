#!/bin/bash
# Phase 3, group 1: third-party package sources and basic tools.
# Run: sudo bash 02-sources-and-tools.sh      Safe to run more than once.
# Test only: ROOT=/some/folder bash 02-sources-and-tools.sh   (writes the source
# files below that folder and installs nothing)
OLD=/mnt/old            # old system (not used by this script)
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
ROOT="${ROOT:-}"
OUT="$(cd "$(dirname "$0")" && pwd)/02-output.txt"

RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || { echo "This is Mint $RELEASE, not $MINT. Stopping."; exit 1; }
BASE=$(. /etc/os-release; echo "$UBUNTU_CODENAME")
[ -n "$ROOT" ] || [ "$(id -u)" = 0 ] || { echo "Please run with sudo."; exit 1; }

KEYS=/etc/apt/keyrings
LISTS=/etc/apt/sources.list.d
mkdir -p "$ROOT$KEYS" "$ROOT$LISTS"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
failed=""

# add NAME KEY-URL FINGERPRINT REPO-URL SUITE COMPONENT
# Downloads the key and adds the source only if the key is the expected one.
add() {
  local name=$1 url=$2 fpr=$3 repo=$4 suite=$5 comp=$6 got
  if ! curl -fsSL -m 60 "$url" -o "$TMP/$name"; then
    echo "FAILED  $name: key download"; failed="$failed $name"; return; fi
  got=$(gpg --homedir "$TMP" --show-keys --with-colons "$TMP/$name" 2>/dev/null | awk -F: '$1=="fpr"{print $10}')
  if ! grep -qx "$fpr" <<<"$got"; then
    echo "FAILED  $name: unexpected signing key, source not added"; failed="$failed $name"; return; fi
  rm -f "$TMP/$name.gpg"
  if grep -q 'BEGIN PGP' "$TMP/$name"; then gpg --homedir "$TMP" --dearmor -o "$TMP/$name.gpg" "$TMP/$name" 2>/dev/null
  else cp "$TMP/$name" "$TMP/$name.gpg"; fi
  install -m 644 "$TMP/$name.gpg" "$ROOT$KEYS/$name.gpg"
  printf 'Types: deb\nURIs: %s\nSuites: %s\nComponents: %s\nArchitectures: amd64\nSigned-By: %s\n' \
    "$repo" "$suite" "$comp" "$ROOT$KEYS/$name.gpg" > "$ROOT$LISTS/$name.sources"
  chmod 644 "$ROOT$LISTS/$name.sources"
  echo "ok      $name"
}

echo "== Package sources for $BASE"
add virtualbox https://www.virtualbox.org/download/oracle_vbox_2016.asc \
    B9F8D658297AF3EFC18D5CDFA2F683C52980AECF \
    https://download.virtualbox.org/virtualbox/debian "$BASE" contrib
add kicad-10 "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0xFDA854F61C4D0D9572BB95E5245D5502FAD7A805" \
    FDA854F61C4D0D9572BB95E5245D5502FAD7A805 \
    https://ppa.launchpadcontent.net/kicad/kicad-10.0-releases/ubuntu "$BASE" main
add protonvpn https://repo.protonvpn.com/debian/public_key.asc \
    84B0D3492C76C9C6F5873C18EDA3E22630349F1C \
    https://repo.protonvpn.com/debian stable main
add brave-browser https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg \
    DBF1A116C220B8C7164F98230686B78420038257 \
    https://brave-browser-apt-release.s3.brave.com stable main
[ -n "$ROOT" ] && { echo "Test run, nothing installed. Failed:${failed:- none}"; exit 0; }

BUILD="git cmake ccache clangd-20 clang-format build-essential gdb"
ARM="gcc-arm-none-eabi gdb-multiarch openocd stlink-tools"
MINGW="gcc-mingw-w64-x86-64-win32 g++-mingw-w64-x86-64-win32"
LIBS="libsdl2-dev libgtkmm-3.0-dev libasound2-dev libflac-dev libi2c-dev libusb-1.0-0-dev
      libusb-dev libncurses-dev libboost-dev libfreetype-dev libsoup2.4-dev libglibmm-2.4-dev"
TERMINAL="mc htop screen tilde jq xclip xdotool wmctrl sshfs sshpass inotify-tools bindfs
          ffmpeg sox dos2unix"
DESKTOP="notepadqq galculator qalculate-gtk kfind gparted baobab hardinfo mugshot atril
         xfce4-clipman gnome-multi-writer"

{
echo "== $(date '+%F %T') Updating package lists"
apt-get update || echo "WARNING: apt-get update reported errors, see above"
for group in BUILD ARM MINGW LIBS TERMINAL DESKTOP; do
  echo "== Installing $group"
  # shellcheck disable=SC2086
  apt-get install -y ${!group} || echo "WARNING: group $group failed"
done
echo "== Result"
for p in $BUILD $ARM $MINGW $LIBS $TERMINAL $DESKTOP; do
  dpkg-query -W -f='${Status}\n' "$p" 2>/dev/null | grep -q 'ok installed' && echo "ok      $p" || echo "MISSING $p"
done
echo "Sources that failed:${failed:- none}"
echo "== Versions the new sources offer"
apt-cache policy virtualbox-7.2 kicad brave-browser proton-vpn-gtk-app proton-vpn-gnome-desktop | grep -E '^[a-z]|Candidate'
} 2>&1 | tee "$OUT"
[ -n "$SUDO_USER" ] && chown "$SUDO_USER": "$OUT"
echo; echo "Finished. Log: $OUT"
