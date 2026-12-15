#!/bin/bash
# WirelessConnect: one-line macOS installer.
#   curl -fsSL https://raw.githubusercontent.com/ranasheikh11/wirelessconnector/main/install.sh | bash
#
# Downloads the latest release, checks its SHA-256 against the published
# SHA256SUMS.txt, copies the app to /Applications and clears the quarantine
# flag (the app is not signed with a paid Apple certificate).

set -euo pipefail

REPO="ranasheikh11/wirelessconnector"
BASE="https://github.com/${REPO}/releases/latest/download"
DMG_NAME="WirelessConnect-macOS.dmg"
APP_NAME="wirelessconnect.app"

WORK="$(mktemp -d)"
MOUNT="${WORK}/mnt"
cleanup() {
  hdiutil detach "$MOUNT" -quiet 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT

echo "Downloading WirelessConnect..."
curl -fL --progress-bar "${BASE}/${DMG_NAME}" -o "${WORK}/${DMG_NAME}"
curl -fsSL "${BASE}/SHA256SUMS.txt" -o "${WORK}/SHA256SUMS.txt"

echo "Verifying download..."
EXPECTED="$(grep " ${DMG_NAME}\$" "${WORK}/SHA256SUMS.txt" | awk '{print $1}')"
ACTUAL="$(shasum -a 256 "${WORK}/${DMG_NAME}" | awk '{print $1}')"
if [ -z "$EXPECTED" ] || [ "$EXPECTED" != "$ACTUAL" ]; then
  echo "Checksum did not match. Nothing was installed." >&2
  exit 1
fi

echo "Installing to /Applications..."
mkdir -p "$MOUNT"
hdiutil attach "${WORK}/${DMG_NAME}" -mountpoint "$MOUNT" -nobrowse -quiet
rm -rf "/Applications/${APP_NAME}"
cp -R "${MOUNT}/${APP_NAME}" /Applications/
xattr -cr "/Applications/${APP_NAME}"

echo "Done. Opening WirelessConnect..."
open "/Applications/${APP_NAME}"
