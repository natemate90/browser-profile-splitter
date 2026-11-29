# Project status

This is an early project. Some parts have been seen working in real use. Others have only passed their tests.

## Seen working in real use

On macOS 26 with Apple Silicon.

- Each profile shows under its own name in Command-Tab, with its recoloured icon.
- A replaced app copy keeps its data, its icon and its browser sync.
- The real download from Brave passes every verification check.
- The daily background run installs and completes a check.
- The link router delivers links to the profile used last.
- The switcher panel appears, counts down and starts a profile that is not running.

## Seen to fail

A new profile copied from an existing profile folder could not read the browser's sync key. Start with an empty profile and join the sync chain inside it.

## Not yet seen in real use

- An actual new browser version passing through the updater to the profiles.
- The message boxes about failures and ready updates.
- The switcher's number keys, Escape and the pause under the pointer.
- The one-command setup, `brave-profile-new.sh`, and the colour window.
- Removing one profile, and the full uninstall.
- [The app](app.md) and its disk image.
- Any macOS version other than 26, and any Intel Mac.

## Tests

```
./tests/test-update.sh
./tests/test-new.sh
./tests/test-uninstall.sh
```

They cover the updater, the launch script, `brave-profile-new.sh` and both removal scripts.

The tests use fake folders and fake tools, with no network. They prove the logic of the scripts. They do not prove real downloads, real signature checks or real removals.

The installer, the icon script, the daily-run scripts, the router scripts and the app have no tests.

The Swift code has its own tests in `tests/SplitterCoreTests`, `tests/psplitTests` and `tests/LinkRouterTests`. With Xcode installed, run them with `swift test`.

With only Apple's command line tools installed, plain `swift test` cannot find the test framework. Use this command.

```
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks; L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib; swift test -Xswiftc -F -Xswiftc $F -Xlinker -F -Xlinker $F -Xlinker -rpath -Xlinker $F -Xlinker -rpath -Xlinker $L
```

## Contributing

Issues and pull requests are welcome at https://github.com/natemate90/browser-profile-splitter.

- Keep changes small. Run the three test scripts and say on which macOS version you tested.
- No `sudo`, no `eval`, no new network hosts and no logos of third parties.
- Report security problems [in private](security-and-privacy.md#report-a-vulnerability).

Your contribution is published under the project's [licence](disclaimer.md#licence). The author may decline any change.

A rewrite in Swift is in progress on this branch. It will give one `psplit` command in place of the separate scripts.

`psplit update` and `psplit profile add`, `icon`, `remove` and `list` exist next to the scripts. They were run on one real Mac.

`psplit autoupdate on`, `off` and `status` install and remove the daily run. `psplit autoupdate on` makes `psplit update` the daily run in place of the bash updater. `psplit autoupdate on`, `psplit router on` and the switcher were run on one real Mac.

`psplit router on`, `off` and `status` install and remove the link router. `psplit uninstall` removes everything.

`psplit profile add --use-existing-data` and `psplit profile renew` are new too.

The other newer commands have only passed their tests. They have not been seen in real use.

The link router is now built from `Sources/LinkRouter`. `router/main.swift` is the older copy that `router/install.sh` still builds.

## Support the author

Browser Profile Splitter is made by `natemate90` in spare time. You can say thanks at https://buymeacoffee.com/natemate90.

A donation is a gift. It buys no support, no features and no warranty.
