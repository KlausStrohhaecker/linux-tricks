#!/bin/bash
# Phase 5: your own locale en_DE (English texts, own formats for dates, numbers, money and units).
#   bash 18-locale.sh               shows what would change
#   sudo bash 18-locale.sh apply    changes it. Safe to run more than once.
OLD=/mnt/old            # old system
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || { echo "This is Mint $RELEASE, not $MINT. Stopping."; exit 1; }
SRC=/usr/local/share/i18n/locales/en_DE; LNK=/usr/share/i18n/locales/en_DE; SUP=/var/lib/locales/supported.d/en_DE
VARS="LC_TIME LC_NUMERIC LC_MONETARY LC_MEASUREMENT"
[ -f "$OLD$SRC" ] || { echo "$OLD$SRC not found. Stopping."; exit 1; }
if [ "$1" != apply ]; then
  for f in $SRC $LNK $SUP; do [ -e $f ] && echo "exists  $f" || echo "new     $f"; done
  echo "change  /etc/default/locale:"
  diff -u /etc/default/locale <(cat /etc/default/locale; for v in $VARS; do grep -q "^$v=" /etc/default/locale || echo "$v=en_DE.UTF-8"; done) | tail -n +3
  exit 0
fi
[ "$(id -u)" = 0 ] || { echo "Please run with sudo."; exit 1; }
set -e
install -D -m 644 "$OLD$SRC" $SRC
[ -e $LNK ] || ln -s $SRC $LNK
mkdir -p "$(dirname $SUP)"; echo "en_DE.UTF-8 UTF-8" > $SUP
locale-gen en_DE | tail -3      # name of the file in supported.d
if ! locale -a | grep -qi '^en_DE\.utf-\?8$'; then localedef -i en_DE -f UTF-8 en_DE.UTF-8; fi
locale -a | grep -i '^en_DE' || { echo "PROBLEM: en_DE was not created"; exit 1; }
# shellcheck disable=SC2086
update-locale $(printf '%s=en_DE.UTF-8 ' $VARS)
echo "== /etc/default/locale is now:"; cat /etc/default/locale
# a new shell, because this one started before the locale existed
LC_ALL=en_DE.UTF-8 bash -c 'printf "Test: %(%x %X)T   %'"'"'.2f\n" -1 1234567.5'
