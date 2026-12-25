# Ovoz

Dictation for the Mac that runs entirely on your computer. Hold a key, speak, and Ovoz types what you said into whatever app you're in. It supports 73 languages, needs no account and no internet once a language is downloaded, and is free.

**Website: [get-ovoz.vercel.app](https://get-ovoz.vercel.app)**

Speech recognition is [tinyasr](https://github.com/dkaraush/tinyasr) by Daniil Karaush. Ovoz is GPL-3.0, like tinyasr.

## Install or update

Paste this into Terminal. It installs the latest Ovoz, or updates the one you have and keeps your history and settings:

```sh
curl -fsSL https://raw.githubusercontent.com/bahriddeen/ovoz/main/install.sh | sh
```

Or install it by hand:

1. Download `Ovoz.zip` from [Releases](../../releases), unzip it, and move **Ovoz** to Applications.
2. The app isn't notarized by Apple, so the first time you open it, right-click **Ovoz** and choose **Open**, then **Open** again. If macOS says the app is damaged, run this once:
   ```sh
   xattr -dr com.apple.quarantine /Applications/Ovoz.app
   ```
3. Follow the setup: allow the microphone and Accessibility. If you use fn, set **System Settings → Keyboard → Press 🌐 key to → Do Nothing**.

You need a Mac with Apple Silicon and macOS 14 or later. Polish and Command Mode use Apple Intelligence, which needs macOS 26.

## Use

| | |
|---|---|
| Hold **fn** | Dictate. Let go and the text is typed at your cursor. |
| Double-tap **fn** | Hands-free. Press fn again to finish. |
| **esc** | Cancel. |
| **⌥ Space** | Start or stop without holding anything. |
| **⌃⌘ V** | Paste your last dictation again. |
| Hold **⌃ + fn** | Command Mode: select text and say how to change it ("make this shorter"). |

You can change any of these keys in Settings. Say "new line", "new paragraph" or "scratch that" while dictating; these commands also work in Russian and Uzbek.

The menu bar icon opens these pages:
- **Home**: your history.
- **Dictionary**: words Ovoz should spell your way.
- **Snippets**: short phrases that expand into longer text.
- **Style**: formal or casual writing for each kind of app.
- **Notes**
- **Languages**
- **Settings**, including Light and Dark appearance.

English, Russian, Ukrainian and Uzbek come with the app. Other languages download when you add them, about 35 MB each.

## Build

You need the Xcode command line tools and Rust (`brew install rustup`, then `rustup default stable`).

```sh
./build.sh               # fetches tinyasr, builds, installs to /Applications
./build.sh --no-install  # builds build/Ovoz.app only
Tests/run.sh             # engine and text tests on real speech
```

Here is what happens to your words, all on the Mac:
1. Voice commands
2. Filler words removed
3. Optional Apple Intelligence polish. It runs only for languages Apple Intelligence supports, and its result is used only if it is a faithful edit.
4. Dictionary
5. Snippets
6. Style
7. Spacing and capitals fitted to the text around the cursor

## Code

| File | What it does |
|---|---|
| `Sources/Engine.swift` | tinyasr: models, language ID, streaming, downloads |
| `Sources/Controller.swift` | Keys, recording and delivery |
| `Sources/TextPipeline.swift` | Text clean-up |
| `Sources/Inserter.swift` | Typing into other apps |
| `Sources/Hotkeys.swift` | Keyboard |
| `Sources/Audio.swift` | Microphone |
| `Sources/AI.swift` | Apple Intelligence |
| `Sources/Store.swift` | Settings and history |
| `Sources/Hub.swift`, `Pill.swift`, `Onboarding.swift` | Interface |
| `site/` | The website: one static page, deployed with `npx vercel deploy --prod` from that folder |
