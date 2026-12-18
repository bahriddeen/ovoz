#!/bin/sh
# Renders every page in light and dark to PNGs (Tests/snapshot.sh <dir>). Needs build/Ovoz.app (./build.sh --no-install).
set -e
cd "$(dirname "$0")/.."
OUT="${1:?usage: Tests/snapshot.sh <dir>}"
T="$(mktemp -d)/Ovoz.app"
ditto build/Ovoz.app "$T"
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 -D SNAPSHOT -import-objc-header Bridge.h -I tinyasr/include \
  Sources/*.swift Tests/Snapshot.swift tinyasr/target/release/libtinyasr.a -o "$T/Contents/MacOS/Ovoz" 2>&1 | grep error: || true
codesign --force -s - "$T"
mkdir -p "$OUT"
OVOZ_SNAPSHOT="$OUT" "$T/Contents/MacOS/Ovoz"
ls "$OUT"
