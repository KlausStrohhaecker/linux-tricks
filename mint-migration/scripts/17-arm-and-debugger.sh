#!/bin/bash
# Two small additions for ARM work.
#   sudo bash 17-arm-and-debugger.sh          both
#   sudo bash 17-arm-and-debugger.sh qemu     only the ARM translator (qemu-user-binfmt from Mint)
#   sudo bash 17-arm-and-debugger.sh gdb      only the STM32CubeIDE debugger fix
# Safe to run more than once.
OLD=/mnt/old            # old system
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
WHAT="${1:-both}"
OUT="$(cd "$(dirname "$0")" && pwd)/17-output.txt"
RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || { echo "This is Mint $RELEASE, not $MINT. Stopping."; exit 1; }
[ "$(id -u)" = 0 ] || { echo "Please run with sudo."; exit 1; }
{
if [ "$WHAT" != gdb ]; then
  echo "== ARM translator"
  DEBIAN_FRONTEND=noninteractive apt-get install -y qemu-user-binfmt || echo "WARNING: install failed"
  dpkg -L qemu-user | grep -E '/qemu-(arm|aarch64)(-static)?$'
  head -5 /proc/sys/fs/binfmt_misc/qemu-aarch64
fi
if [ "$WHAT" != qemu ]; then
  echo "== STM32CubeIDE debugger"
  for g in /opt/st/stm32cubeide_*/plugins/*gnu-tools-for-stm32*/tools/bin/arm-none-eabi-gdb; do
    [ -e "$g" ] || { echo "WARNING: debugger not found"; continue; }
    b=$(dirname "$g"); l="$b/../oldlibs"; mkdir -p "$l"
    # the two old libraries, for this debugger only
    for f in libncurses.so.5 libtinfo.so.5; do cp -L "$OLD/usr/lib/x86_64-linux-gnu/$f" "$l/$f" || echo "WARNING: $f not copied"; done
    if file -b "$g" | grep -q ELF; then mv "$g" "$g.real"; fi
    printf '#!/bin/sh\n# starts the original debugger with two libraries Mint 27 no longer has\nd=$(dirname "$(readlink -f "$0")")\nLD_LIBRARY_PATH="$d/../oldlibs${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" exec "$d/arm-none-eabi-gdb.real" "$@"\n' > "$g"
    chmod 755 "$g" "$l"; chmod 644 "$l"/*
    "$g" --version | head -1
  done
fi
echo "== finished"
} 2>&1 | tee "$OUT"
[ -n "$SUDO_USER" ] && chown "$SUDO_USER": "$OUT"
