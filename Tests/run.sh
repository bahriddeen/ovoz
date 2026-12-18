#!/bin/sh
# Runs Tests/selftest.swift against build/Ovoz.app's models (run ./build.sh first).
# Test speech comes from macOS `say`, decoded by the app's own decodeAudio (no Uzbek voice: the Kazakh one reads Uzbek text).
set -e
cd "$(dirname "$0")/.."
W=$(mktemp -d)
T=$W/T.app/Contents
mkdir -p "$T/MacOS" && cp Tests/selftest.swift "$T/main.swift" && ln -s "$PWD/build/Ovoz.app/Contents/Resources" "$T/Resources"
say -o "$W/en.aiff" "Hello, this is a test of the local speech recognition library. It should work offline."
say -v Milena -o "$W/ru.aiff" "Привет, это проверка локального распознавания речи."
say -v Aru -o "$W/uz.aiff" "Salom, bugun havo juda yaxshi. Men kompyuterda ishlayapman."
swiftc -O -swift-version 5 -import-objc-header Bridge.h -I tinyasr/include Sources/Engine.swift Sources/Catalog.swift Sources/TextPipeline.swift Sources/Audio.swift "$T/main.swift" \
  tinyasr/target/release/libtinyasr.a -o "$T/MacOS/selftest" 2>&1 | grep error || true
"$T/MacOS/selftest" "$W"
