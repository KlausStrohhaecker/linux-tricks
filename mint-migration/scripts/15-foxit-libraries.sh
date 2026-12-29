#!/bin/bash
# Gives Foxit Reader the old libraries that Mint 27 no longer has. Only Foxit uses them.
# Run: bash 15-foxit-libraries.sh     No sudo. Safe to run more than once.
OLD=/mnt/old            # old system
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || { echo "This is Mint $RELEASE, not $MINT. Stopping."; exit 1; }
F="/home/$OLDUSER/opt/foxitsoftware/foxitreader"
for l in libxml2.so.2 libicuuc.so.74 libicudata.so.74; do
  if [ -e "$F/lib/$l" ]; then echo "already there  $l"
  else cp -L --preserve=mode,timestamps "$OLD/usr/lib/x86_64-linux-gnu/$l" "$F/lib/$l" && echo "copied  $l"; fi; done
ldd "$F/FoxitReader" | grep 'not found' || echo "all libraries found"
