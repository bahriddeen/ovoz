# Ovoz

Dictation for the Mac that runs entirely on your computer. Hold a key, speak, and Ovoz types what you said into whatever app you're in. It understands 73 languages, its own windows speak Uzbek, Russian and English, and it needs no account and no internet once a language is downloaded.

**Website: [ovoz.bahriddin.com](https://ovoz.bahriddin.com)**

The ready-made app is sold once, without a subscription: it opens with a license key, which you can [buy on the website](https://ovoz.bahriddin.com/en/pricing). The source is here for anyone to read, change and build.

Speech recognition is [tinyasr](https://github.com/dkaraush/tinyasr) by Daniil Karaush. Ovoz is GPL-3.0, like tinyasr.

## Install or update

Paste this into Terminal. It installs the latest Ovoz, or updates the one you have and keeps your history and settings:

```sh
curl -fsSL https://raw.githubusercontent.com/bahriddeen/ovoz/main/install.sh | sh
```

Or install it by hand:

1. Download [`Ovoz.zip`](https://ovoz.bahriddin.com/Ovoz.zip), unzip it, and move **Ovoz** to Applications.
2. The app isn't notarized by Apple, so macOS stops it the first time you open it. In **System Settings → Privacy & Security**, press **Open Anyway**. If macOS says the app is damaged, run this once:
   ```sh
   xattr -dr com.apple.quarantine /Applications/Ovoz.app
   ```
3. Follow the setup: enter the key from your email, allow the microphone and Accessibility. If you use fn, set **System Settings → Keyboard → Press 🌐 key to → Do Nothing**.

You need a Mac with Apple Silicon and macOS 14 or later. Polish and editing by voice use Apple Intelligence, which needs macOS 26.

## Use

| | |
|---|---|
| Hold **fn** | Dictate. Let go and the text is typed at your cursor. |
| Double-tap **fn** | Hands-free. Press fn again to finish. |
| **esc** | Cancel. |
| **⌥ Space** | Start or stop without holding anything. |
| **⌃⌘ V** | Paste your last dictation again. |
| Hold **⌃ + fn** | Edit by voice: select text and say how to change it ("make this shorter"). |

In Settings you can choose another key to hold and record your own shortcuts. The capsule at the bottom of the screen shows your words as you speak; clicking it starts dictation too. Say "new line", "new paragraph" or "scratch that" while dictating; these commands also work in Russian and Uzbek.

The menu bar icon opens the window with these pages:
- **History**: what you've said, day by day, with search. Correct a text, and Ovoz offers to remember the word.
- **Recordings**: audio and video files turned into text and subtitles, saved next to the file.
- **Notes**: room for longer texts.
- **Dictionary**: names and terms Ovoz must spell your way.
- **Snippets**: say two words, get a whole text.
- **Style**: formal, casual or very casual, for each kind of app.
- **Languages**: what Ovoz listens for.
- **Settings**: look, keys, writing, microphone and privacy.

English, Russian, Ukrainian and Uzbek come with the app. Other languages download when you add them, about 35 MB each.

## Build

You need the Xcode command line tools and Rust (`brew install rustup`, then `rustup default stable`).

```sh
./build.sh               # fetches tinyasr, builds, installs to /Applications
./build.sh --no-install  # builds build/Ovoz.app only
Tests/run.sh             # engine, text and storage tests, on real speech
Tests/snapshot.sh <dir>  # photographs of every page and state, with sample data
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
| `Sources/Engine.swift`, `Catalog.swift` | tinyasr: models, language ID, streaming, downloads |
| `Sources/License.swift` | The license key |
| `Sources/Controller.swift` | Keys, recording and delivery |
| `Sources/TextPipeline.swift` | Text clean-up |
| `Sources/Inserter.swift` | Typing into other apps |
| `Sources/Hotkeys.swift` | Keyboard |
| `Sources/Audio.swift` | Microphone |
| `Sources/AI.swift` | Apple Intelligence |
| `Sources/Files.swift` | Recordings to text and subtitles |
| `Sources/Store.swift` | Settings, history, notes: everything that's saved |
| `Sources/Hub.swift`, `*Page.swift`, `WordsPages.swift` | The window and its pages |
| `Sources/Pill.swift`, `Menus.swift`, `Onboarding.swift` | The capsule, the menus, the first launch |
| `Sources/Theme.swift`, `Cloth.swift`, `Fonts/` | The look: colours, controls, the woven background, Geologica (OFL) |
| `Sources/Strings.swift`, `Languages/` | Interface languages, and the texts macOS shows when it asks for a permission |
