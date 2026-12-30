#!/bin/sh
# Runs Tests/selftest.swift against build/Ovoz.app's models (run ./build.sh first).
# Test speech comes from macOS `say`, decoded by the app's own decodeAudio (no Uzbek voice: the Kazakh one reads Uzbek text).
set -e
cd "$(dirname "$0")/.."
W=$(mktemp -d)
# macOS keeps the test's settings in your Library in spite of its own home folder
trap 'defaults delete ovoz-selftest 2>/dev/null; rm -rf "$W" "$HOME/Library/Preferences/ovoz-selftest.plist"' EXIT
T=$W/T.app/Contents
mkdir -p "$T/MacOS" && cp Tests/selftest.swift "$T/main.swift" && ln -s "$PWD/build/Ovoz.app/Contents/Resources" "$T/Resources"
say -o "$W/en.aiff" "Hello, this is a test of the local speech recognition library. It should work offline."
say -v Milena -o "$W/ru.aiff" "Привет, это проверка локального распознавания речи."
say -v Aru -o "$W/uz.aiff" "Salom, bugun havo juda yaxshi. Men kompyuterda ishlayapman."
swiftc -Onone -j 8 -swift-version 5 -target arm64-apple-macos14.0 -import-objc-header Bridge.h -I tinyasr/include \
  $(ls Sources/*.swift | grep -v /main.swift) "$T/main.swift" tinyasr/target/release/libtinyasr.a -o "$T/MacOS/ovoz-selftest" 2>&1 | grep error: || true
# its own home folder: the tests write a history, and it must not be yours
mkdir -p "$W/home" && CFFIXED_USER_HOME="$W/home" "$T/MacOS/ovoz-selftest" "$W"
