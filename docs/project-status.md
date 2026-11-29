# Project status

This is an early project, written in Swift. Some parts have been seen working on a real Mac. Others have only passed their tests.

## Seen working on a real Mac

On one Mac with Apple Silicon and macOS 26.6.

- A real update: the download from Brave passed every signature check.
- A profile added, its icon changed and the profile removed, all through `psplit`.
- The daily check, installed and run.
- The link router as the default browser, with the switcher.
- `make dmg` building the app and the disk image.
- The app opened and showed the existing profiles, and the Links, Updates and Advanced panes.
- The app's "Update Installed Parts" button replaced the installed programs.

## Seen to fail

A new profile copied from an existing profile folder could not read the browser's sync key. So the tool does not offer that copy. Start with an empty profile and join the sync chain inside it.

## Not yet seen on a real Mac

- Adding, editing and removing a profile through the app's sheets.
- Uninstalling through the app.
- The first open of a downloaded disk image.
- A real new Brave version passing through the updater to the profiles.
- Any macOS version other than 26.6, and any Intel Mac.

## Build

You need Apple's command line tools. The `Makefile` is the only build entry.

| Command | What it does |
| --- | --- |
| `make build` | Builds `psplit`, `Launcher`, `LinkRouter` and the app's program in `.build/release/`. |
| `make test` | Runs the tests. |
| `make app` | Builds `dist/Browser Profile Splitter.app`. |
| `make dmg` | Builds the app and its disk image in `dist/`. |

## Tests

```
make test
```

The 761 tests are in `Tests/`. They passed four times in a row on that Mac.

- They use fake folders and fake tools, with no network.
- They prove the logic. They do not prove real downloads or real removals.
- The app's tests cover its logic without a window. They do not prove how a screen looks or what a click does.
- Some tests build an install as the older shell scripts made it. They prove that such a setup is taken over.

`make test` passes extra options, so the test framework of Apple's command line tools is found. With Xcode installed, plain `swift test` works too.

## Contributing

Issues and pull requests are welcome at https://github.com/natemate90/browser-profile-splitter.

- Read [AGENTS.md](../AGENTS.md) first. It holds the principles and the hard rules.
- Keep changes small. Run `make test` and say on which macOS version you tested.
- No `sudo`, no `eval`, no new network hosts and no logos of third parties.
- Report security problems [in private](security-and-privacy.md#report-a-vulnerability).

Your contribution is published under the project's [licence](disclaimer.md#licence). The author may decline any change.

## Support the author

Browser Profile Splitter is made by `natemate90` in spare time. You can say thanks at https://buymeacoffee.com/natemate90.

A donation is a gift. It buys no support, no features and no warranty.
