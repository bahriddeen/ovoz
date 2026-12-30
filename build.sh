#!/bin/sh
# Builds Ovoz.app and installs it to /Applications. Needs Rust (brew install rustup) and the Xcode command line tools.
#   ./build.sh               build and install
#   ./build.sh --no-install  build only (build/Ovoz.app)
set -e
cd "$(dirname "$0")"
export PATH="/opt/homebrew/opt/rustup/bin:$HOME/.cargo/bin:$PATH"
export MACOSX_DEPLOYMENT_TARGET=14.0

# tinyasr, pinned to the commit Ovoz was built and tested with (models included)
TINYASR=fcb04d3b46fde69a6f73461a75567f94d613f0f9
if [ ! -d tinyasr ]; then
  git clone --filter=blob:none --no-checkout https://github.com/dkaraush/tinyasr.git
  (cd tinyasr && git sparse-checkout set --no-cone '/*' '!/models/*' '/models/en-ru-uk.tzf.gz' '/models/uz.tzf.gz' \
      '/models/silero_vad.onnx.gz' '/models/tinypar.tpar.gz' '/models/tinylid.bin.gz' && git checkout -q $TINYASR)
fi
(cd tinyasr && cargo build --release --features c-api)

APP=build/Ovoz.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 -import-objc-header Bridge.h -I tinyasr/include \
  Sources/*.swift tinyasr/target/release/libtinyasr.a -o "$APP/Contents/MacOS/Ovoz"
cp -R Fonts/* Languages/* "$APP/Contents/Resources/"
cp Info.plist AppIcon.icns "$APP/Contents/" && mv "$APP/Contents/AppIcon.icns" "$APP/Contents/Resources/"
for f in en-ru-uk.tzf uz.tzf silero_vad.onnx tinypar.tpar tinylid.bin; do
  gunzip -c "tinyasr/models/$f.gz" > "$APP/Contents/Resources/$f"
done

# A fixed certificate (signing/, made once, never committed) keeps the app's identity across rebuilds, so macOS
# keeps the Microphone and Accessibility permissions. Without it, ad-hoc signing: each build is a new app to macOS.
KC="$PWD/signing/ovoz.keychain-db"
if [ -f "$KC" ]; then
  security unlock-keychain -p "$(cat signing/keychain-password)" "$KC"
  codesign --force --deep --keychain "$KC" -s "Ovoz Local Signing" "$APP"
else
  codesign --force --deep -s - "$APP"
fi

if [ "$1" != "--no-install" ]; then
  pkill -x Ovoz 2>/dev/null || true
  rm -rf /Applications/Ovoz.app && ditto "$APP" /Applications/Ovoz.app
  echo "Installed /Applications/Ovoz.app"
fi
