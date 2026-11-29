# Browser Profile Splitter

**Every Brave profile as its own Mac app. Switch between them with Command-Tab.**

[![Buy me a coffee](https://img.shields.io/badge/Buy%20me%20a%20coffee-FFDD00?logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/natemate90)
[![CI](https://github.com/natemate90/browser-profile-splitter/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/natemate90/browser-profile-splitter/actions/workflows/ci.yml)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue)](LICENSE)

![Command-Tab showing three profiles as separate apps: Work, Personal and Client A](docs/screenshots/command-tab.png)

- **One app per profile**, each with its own name, colour and logo.
- **Links open in the profile you used last.** Press `1` to `9` to pick another.
- **Brave stays up to date.** It is fetched from Brave's servers and verified before use.
- **No `sudo`, no telemetry.** Written in Swift. It never runs a shell.

<p>
  <img src="docs/screenshots/switcher.png" width="400" alt="The switcher panel with three profiles, number keys and a countdown bar">
  <img src="docs/screenshots/windows.png" width="400" alt="Three browser windows, each in the colour of its profile">
</p>

## Install

For Macs with Apple Silicon. A ready-made download is not published yet, so you build it yourself. Run each step in Terminal.

1. Install Apple's command line tools. Building needs them. Skip this if you have them.

   ```
   xcode-select --install
   ```

2. Get the code.

   ```
   git clone https://github.com/natemate90/browser-profile-splitter
   cd browser-profile-splitter
   ```

Then choose one of two ways.

### A. The app

1. `make dmg` builds the app and puts a disk image in `dist/`.
2. `open dist/Browser-Profile-Splitter-*.dmg` opens the disk image. Drag the app onto Applications.
3. Open the app. If macOS blocks it, go to System Settings, Privacy & Security, and click "Open Anyway".
4. The welcome screen does the rest. It fetches Brave and sets up your first profile.

### B. The command line

1. `make build` builds the programs in `.build/release/`.
2. `.build/release/psplit update` fetches Brave from Brave's servers and verifies it.
3. `.build/release/psplit profile add Work` asks for a colour, a logo and a label. Then it sets the profile up and opens it.
4. `.build/release/psplit autoupdate on` checks for a new Brave every day.
5. `.build/release/psplit router on` installs the link router. Choose "Brave Link Router" as your default browser in System Settings.

In the new Brave window, open Settings, then Sync, and join your sync chain.

Everything else is in the [docs](docs/README.md): the app, icons, updates, the link router, uninstall and security.

## Disclaimer

Unofficial and early. Not affiliated with or endorsed by Brave Software, Inc. or Apple Inc. It is not a security sandbox.

This project ships no browser and no logo files. The screenshots show what the tool made on a test Mac. The icon and the name belong to their owner. They are shown only to illustrate what the tool does.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND. THE AUTHORS ARE NOT LIABLE FOR ANY DAMAGE OR LOSS FROM ITS USE. You use it at your own risk. The [full disclaimer](docs/disclaimer.md#disclaimer) and the [MIT licence](LICENSE) apply.
