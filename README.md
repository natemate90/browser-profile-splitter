# Browser Profile Splitter

**Every Brave profile as its own Mac app. Switch between them with Command-Tab.**

[![Buy me a coffee](https://img.shields.io/badge/Buy%20me%20a%20coffee-FFDD00?logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/natemate90)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue)](LICENSE)

![The switcher panel with five profiles, number keys and a countdown bar](docs/switcher.png)

- **One app per profile**, each with its own name, colour and logo.
- **Links open in the profile you used last.** Press `1` to `9` to pick another.
- **Brave updates itself**, fetched from Brave and verified before use.
- **No `sudo`, no telemetry.** Shell scripts and three small Swift programs.

## Install

For Macs with Apple Silicon. Run each step in Terminal.

1. Install Apple's command line tools. Two small helpers are built on your Mac with them. Skip this if you have them.

   ```
   xcode-select --install
   ```

2. Get the code.

   ```
   git clone https://github.com/natemate90/browser-profile-splitter
   cd browser-profile-splitter
   ```

3. Fetch Brave from Brave's servers and verify it. This takes a few minutes.

   ```
   ./brave-profile-update.sh
   ```

4. Make a profile. It asks for a name, a colour and a logo, then opens the new profile.

   ```
   ./brave-profile-new.sh
   ```

5. In the new Brave window, open Settings, then Sync. Join your sync chain.

6. Check for a new Brave every day.

   ```
   ./brave-profile-update-install.sh
   ```

7. Optional: install the link router. Then choose "Brave Link Router" under System Settings, Desktop & Dock, "Default web browser".

   ```
   ./router/install.sh
   ```

There is also an app that does these steps in a window, without Terminal. See [The app](docs/app.md).

Everything else is in the [docs](docs/README.md): icons, updates, the link router, uninstall and security.

## Disclaimer

Unofficial and early. Not affiliated with or endorsed by Brave Software, Inc. or Apple Inc. It is not a security sandbox.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND. THE AUTHORS ARE NOT LIABLE FOR ANY DAMAGE OR LOSS FROM ITS USE. You use it at your own risk. The [full disclaimer](docs/disclaimer.md#disclaimer) and the [MIT licence](LICENSE) apply.
