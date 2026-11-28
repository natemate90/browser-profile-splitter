# Browser Profile Splitter

**Every Brave profile as its own Mac app. Switch between them with Command-Tab.**

[![Buy me a coffee](https://img.shields.io/badge/Buy%20me%20a%20coffee-FFDD00?logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/natemate90)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue)](LICENSE)

![The switcher panel with five profiles, number keys and a countdown bar](docs/switcher.png)

- **One app per profile**, each with its own name, colour and logo.
- **Links open in the profile you used last.** Press `1` to `9` to pick another.
- **Brave updates itself**, fetched from Brave and verified before use.
- **No `sudo`, no telemetry.** Shell scripts and two small Swift programs.

## Quick start

For Macs with Apple Silicon. Needs the Xcode Command Line Tools.

```
git clone https://github.com/natemate90/browser-profile-splitter
cd browser-profile-splitter
./brave-profile-update.sh
./brave-profile-new.sh
```

Everything else is in the [manual](docs/MANUAL.md): the link router, daily updates, icons, uninstall and security.

## Disclaimer

Unofficial and early. Not affiliated with or endorsed by Brave Software, Inc. or Apple Inc. It is not a security sandbox.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND. THE AUTHORS ARE NOT LIABLE FOR ANY DAMAGE OR LOSS FROM ITS USE. You use it at your own risk. The [full disclaimer](docs/MANUAL.md#disclaimer) and the [MIT licence](LICENSE) apply.
