#!/bin/bash
# Phase 3, group 3: programs that are not in a package source.
# Run WITHOUT sudo: bash 04-downloads.sh     (it asks for the password itself)
# Safe to run more than once; what is already installed is skipped.
OLD=/mnt/old            # old system (not used by this script)
OLDUSER=ksl             # user name on both systems
MINT=27                 # Mint version this script was checked for
OUT="$(cd "$(dirname "$0")" && pwd)/04-output.txt"

# For a later migration: look up the current versions and checksums.
GITHUB_URL=https://github.com/shiftkey/desktop/releases/download/release-3.4.13-linux1/GitHubDesktop-linux-amd64-3.4.13-linux1.deb
GITHUB_SHA256=8b5577761c7900cac2896b5fbc1d88f5aea48b6ce771437262be2a66ab38d987
PROTON_URL=https://proton.me/download/authenticator/linux/ProtonAuthenticator_1.1.7_amd64.deb
PROTON_SHA512=6d4306b4c3ee09cbf567063218169266b0690b38c8e33606e3837c3a3808bbf08735d53051b6b5295312a272ca7b6048825b0d69c382fd90ae4397436bdf664a
FLATPAKS="com.github.marktext.marktext com.thincast.client"

RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || { echo "This is Mint $RELEASE, not $MINT. Stopping."; exit 1; }
[ "$(id -un)" = "$OLDUSER" ] || { echo "Please run as $OLDUSER, without sudo."; exit 1; }
sudo -v || exit 1

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
chmod 755 "$TMP"        # apt reads the downloaded file as another user

installed() { dpkg-query -W -f='${Status}\n' "$1" 2>/dev/null | grep -q '^install ok installed'; }

# deb PACKAGE URL SUMTOOL CHECKSUM
deb() {
  echo "== $1"
  if installed "$1"; then echo "already installed"; return; fi
  curl -fL --no-progress-meter "$2" -o "$TMP/$1.deb" || { echo "WARNING: download failed"; return; }
  echo "$4  $TMP/$1.deb" | "$3" -c --quiet - || { echo "WARNING: wrong checksum, not installed"; return; }
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$TMP/$1.deb" || echo "WARNING: install failed"
}

{
echo "== $(date '+%F %T')"
deb github-desktop "$GITHUB_URL" sha256sum "$GITHUB_SHA256"
deb proton-authenticator "$PROTON_URL" sha512sum "$PROTON_SHA512"

echo "== Flatpaks"
# shellcheck disable=SC2086
sudo flatpak install --system --noninteractive -y flathub $FLATPAKS || echo "WARNING: flatpak reported errors"

echo "== claude command (official installer, checks its own download)"
if [ -x "$HOME/.local/bin/claude" ]; then echo "already installed"
elif curl -fsSL https://claude.ai/install.sh -o "$TMP/install.sh"; then
  bash "$TMP/install.sh" || echo "WARNING: installer failed"
else echo "WARNING: download failed"; fi

echo "== Result"
for p in github-desktop proton-authenticator; do
  installed "$p" && dpkg-query -W -f='ok      ${Package} ${Version}\n' "$p" || echo "MISSING $p"; done
for f in $FLATPAKS; do flatpak info "$f" >/dev/null 2>&1 && echo "ok      $f" || echo "MISSING $f"; done
[ -x "$HOME/.local/bin/claude" ] && echo "ok      claude $("$HOME/.local/bin/claude" --version)" || echo "MISSING claude"
} 2>&1 | tee "$OUT"
echo; echo "Finished. Log: $OUT"
