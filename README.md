# Browser Profile Splitter

**Every Brave or Chrome profile as its own Mac app. Switch between them with Command-Tab.**

[![Buy me a coffee](https://img.shields.io/badge/Buy%20me%20a%20coffee-FFDD00?logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/natemate90)
[![CI](https://github.com/natemate90/browser-profile-splitter/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/natemate90/browser-profile-splitter/actions/workflows/ci.yml)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue)](LICENSE)

![Command-Tab showing three profiles as separate apps: Work, Personal and Client A](docs/screenshots/command-tab.png)

> **Experimental. Use at your own risk.** This is an early, unofficial tool. Keep a backup of anything you cannot lose.

- **One app per profile**, each with its own name, colour and logo.
- **Links open in the profile you used last.** Press `1` to `9` to pick another.
- **Brave stays up to date.** It is fetched from Brave's servers and verified before use.
- **Chrome works too.** A Chrome profile copies the Google Chrome in `/Applications`. See [Chrome profiles](docs/app.md#chrome-profiles).
- **No `sudo`, no telemetry.** Written in Swift. It never runs a shell.

<p>
  <img src="docs/screenshots/switcher.png" width="400" alt="The switcher panel with three profiles, number keys and a countdown bar">
  <img src="docs/screenshots/windows.png" width="400" alt="Three browser windows, each in the colour of its profile">
</p>

## Install

For Macs with Apple Silicon.

1. [Download the newest disk image.](https://github.com/natemate90/browser-profile-splitter/releases/latest)
2. Open it and drag the app onto Applications.
3. Open the app. macOS blocks it the first time. Go to System Settings, Privacy & Security, and click "Open Anyway".
4. Follow the welcome screen. It fetches Brave and sets up your first profile.

In each new Brave window, open Settings, then Sync, and join your sync chain.

Want to build it yourself, or use the command line? See [Install: extras](docs/install.md). Everything else is in the [docs](docs/README.md).

## Disclaimer

Unofficial and experimental. Not affiliated with or endorsed by Brave Software, Inc., Google LLC or Apple Inc. It is not a security sandbox.

This project ships no browser and no logo files. The screenshots show what the tool made on a test Mac. The icon and the name belong to their owner. They are shown only to illustrate what the tool does.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND. THE AUTHORS ARE NOT LIABLE FOR ANY DAMAGE OR LOSS FROM ITS USE. You use it at your own risk. The [full disclaimer](docs/disclaimer.md#disclaimer) and the [MIT licence](LICENSE) apply.
