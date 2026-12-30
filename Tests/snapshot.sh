#!/bin/sh
# Photographs every page and state in light and dark, with sample data: Tests/snapshot.sh <dir>
# Needs build/Ovoz.app (./build.sh --no-install). OVOZ_ONLY=<regex>, OVOZ_TONGUE=uz|ru|en and OVOZ_SIZE=1080x720 narrow it down.
set -e
cd "$(dirname "$0")/.."
OUT="${1:?usage: Tests/snapshot.sh <dir>}"
W=$(mktemp -d)
T="$W/Ovoz.app"
ditto build/Ovoz.app "$T"
# its own name and home folder: your settings and history stay out of it
plutil -replace CFBundleIdentifier -string uz.ovoz.snapshot "$T/Contents/Info.plist"
swiftc -Onone -j 8 -swift-version 5 -target arm64-apple-macos14.0 -D SNAPSHOT -import-objc-header Bridge.h -I tinyasr/include \
  Sources/*.swift Tests/Snapshot.swift tinyasr/target/release/libtinyasr.a -o "$T/Contents/MacOS/Ovoz" 2>"$W/log" || { grep error: "$W/log"; exit 1; }
codesign --force -s - "$T" 2>/dev/null
mkdir -p "$OUT" "$W/home"
CFFIXED_USER_HOME="$W/home" OVOZ_SNAPSHOT="$OUT" "$T/Contents/MacOS/Ovoz"
defaults delete uz.ovoz.snapshot 2>/dev/null || true
rm -rf "$W" "$HOME/Library/Preferences/uz.ovoz.snapshot.plist"
ls "$OUT"
