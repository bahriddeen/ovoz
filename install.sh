#!/bin/sh
# Installs Ovoz, or updates it to the latest release. History, settings and permissions are kept.
#   curl -fsSL https://raw.githubusercontent.com/bahriddeen/ovoz/main/install.sh | sh
set -e
APP=/Applications/Ovoz.app

[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || { echo "Ovoz needs a Mac with Apple Silicon."; exit 1; }
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || { echo "Ovoz needs macOS 14 or later."; exit 1; }
[ -w /Applications ] || { echo "You need an administrator account to install into /Applications."; exit 1; }

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
echo "Downloading Ovoz (about 75 MB)..."
curl -fL --progress-bar -o "$T/Ovoz.zip" https://github.com/bahriddeen/ovoz/releases/latest/download/Ovoz.zip
ditto -x -k "$T/Ovoz.zip" "$T"
# only accept an app signed with Ovoz's own certificate; the old app is untouched until this passes
codesign --verify --deep --strict -R='identifier "uz.ovoz.app" and certificate leaf = H"0b821a7eb2db04203a16beb7f9a476abd3020757"' "$T/Ovoz.app"

pkill -x Ovoz 2>/dev/null && sleep 1 || true
[ ! -e "$APP" ] || mv "$APP" "$T/old.app"
mv "$T/Ovoz.app" "$APP" || { [ ! -e "$T/old.app" ] || mv "$T/old.app" "$APP"; exit 1; }
open "$APP"
echo "Ovoz $(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist") is installed."
