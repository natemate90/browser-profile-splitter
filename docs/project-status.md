# Project status

This is an early project, written in Swift. Some parts have been seen working on a real Mac. Others have only passed their tests.

## Seen working on a real Mac

On one Mac with Apple Silicon and macOS 26.6. Where it says so, on a test Mac with macOS 26.6.2 instead.

- A real update: the download from Brave passed every signature check.
- A profile added, its icon changed and the profile removed, all through `psplit`.
- The daily check, installed and run.
- The link router as the default browser, with the switcher.
- `make dmg` building the app and the disk image.
- The app opened and showed the existing profiles, and the Links, Updates and Advanced panes.
- The app's "Finish Update" button, then called "Update Installed Parts", replaced the installed programs.
- On a test Mac: rules added, changed, dragged and removed in the Links pane. Escape brought a site back, and Undo brought a removed rule back.
- On a test Mac: rules exported to a CSV file and imported again. A file with a bad row changed nothing.
- On a test Mac: clicked links that followed a rule, with one profile and with several. One waited for an open switcher, and the next switcher took its key press.
- On a test Mac with Chrome 158: a Chrome profile added with `psplit` and through the app, opened and removed. The copy kept Google's signature with its own icon, in the Dock too. Google's updater stayed on `/Applications`, and `psplit update` pointed it back after it was moved by hand.
- On a test Mac: a Dock icon on a profile's app copy raised the warning, and the button for it, now "Repair", swapped it for the launcher in the same place. The other Dock icons stayed the same, and the open profile kept running. With the launcher already in the Dock, only the icon of the copy went.
- On a test Mac: a Brave started from a profile's app copy without the launcher raised the warning, and the warning went when that Brave quit. "Repair" fixed the Dock icon and set a lost icon again in one click. For an open profile it fixed only the Dock icon.
- On a test Mac: `A` and a number key in the switcher made a rule, and the next link to that site skipped the switcher. The countdown stayed off after the pointer left the panel. A rule that could not be stored kept the panel open.

## Seen to fail

A new profile copied from an existing profile folder could not read the browser's sync key. So the tool does not offer that copy. Start with an empty profile and join the sync chain inside it.

## Not yet seen on a real Mac

- Adding, editing and removing a profile through the app's sheets.
- Uninstalling through the app.
- The app updating itself with Sparkle. A hand test on the test Mac follows the first release with Sparkle.
- Rules with VoiceOver, moved with the right-click menu, with a missing profile, or in a long list.
- Rules in files saved by Numbers and Excel, a long CSV file, and files in Desktop, Documents or Downloads, where macOS may ask for access.
- Keyboard focus between switchers while a profile is still opening a link.
- Copying a link in the switcher, with a click, `C` and Command-C.
- The first open of a downloaded disk image.
- A real new Brave version passing through the updater to the profiles.
- A real new Chrome version in `/Applications` passing to a Chrome profile.
- Opening `chrome://settings/help` in a Chrome copy, and the daily check pointing Google's updater back after that.
- Any macOS version other than 26.6, and any Intel Mac.

## Build

You need Apple's command line tools. The `Makefile` is the only build entry.

| Command | What it does |
| --- | --- |
| `make build` | Builds `psplit`, `Launcher`, `LinkRouter` and the app's program in `.build/release/`. |
| `make test` | Runs the tests. |
| `make lint` | Runs only the repository rules. |
| `make app` | Builds `dist/Browser Profile Splitter.app`. |
| `make dmg` | Builds the app and its disk image in `dist/`. |
| `make appcast` | Writes Sparkle's signed feed for the notarized disk image in `dist/appcast/`. Needs the private key. |
| `make walkthrough` | Installs the app in `/Applications` and clicks through it. Test Mac only. |

## Tests

```
make test
```

The 1047 tests are in `Tests/`. CI runs them for every pull request. Earlier versions of them passed on a Mac with only the command line tools installed.

- They use fake folders and fake tools, with no network.
- They prove the logic. They do not prove real downloads or real removals.
- The app's tests cover its logic without a window. They do not prove how a screen looks or what a click does.
- Some tests build an install as the older shell scripts made it. They prove that such a setup is taken over.

`make test` asks `xcode-select -p` which tools are active. With only Apple's command line tools it passes extra options, so their test framework is found. With full Xcode it passes none.

## Checks that run without a person

| Check | Where it runs | What it proves |
| --- | --- | --- |
| CI, `.github/workflows/ci.yml` | GitHub, on every push and pull request | `make test` passes and `make dmg` builds on a clean Apple Silicon Mac. The disk image and its checksum are kept as a workflow artifact. |
| `make lint` | Anywhere the tests run | The rules in [AGENTS.md](../AGENTS.md) hold: no comments, no shell, no environment switches, nothing private, no `.sh` files, and every link and anchor in the README and `docs/` leads somewhere. Sparkle is pinned to one exact version, and `packaging/Info.plist` holds Sparkle's eight keys as decided. |
| `make walkthrough` | A throwaway test Mac only | The installed app can be driven through its window: the update bar, new profile, remove, reuse kept data, delete data, a Chrome profile, Updates and Links. In Links it adds, changes, drags and removes rules, uses Undo, and exports and imports them. It also opens a link that follows a rule. It checks the files on disk after most steps. |

`make walkthrough` adds and removes a profile named "Walkthrough Test" and turns the daily check off and on. When Google Chrome is in `/Applications`, it also adds a Chrome profile named "Walkthrough Chrome". It checks that the copy runs with `--disable-updater-scheduler` and that Google's updater still updates `/Applications/Google Chrome.app`. Then it removes that profile and its data. It adds rules for `walkthrough.example`, and a folder named "Walkthrough Test CSV" in the home folder. At the end it removes that folder and puts back the link settings, the last click and the last used profile. The router log keeps its entry for the test link. It refuses to run when one of those files cannot be read. It refuses to run unless the file `~/.walkthrough-allowed` exists. Create that file by hand on the test Mac, never on a Mac you use. The process that runs it needs the Accessibility permission. It prints PASS or FAIL for each step and exits with an error if one failed.

It needs the link router and two other profiles. Quit the app before you start it. Do not use the Mac while it runs: it moves the pointer and types. The update bar is only checked when an installed part differs. The walkthrough does not prove a switcher with several profiles.

The walkthrough does not choose a colour in the colour window of macOS. The profile gets the usual colour. It does not prove how a screen looks.

## Releases

Every merge into `main` is released. Each pull request raises the version in `Sources/SplitterCore/Shared/ProductVersion.swift`. CI fails when that version already has a tag.

After a merge, CI tests and builds that commit. It then makes the tag and the release. The release holds the disk image from that CI run and its checksum. If any step fails, nothing is released.

CI does not mark the release "latest". `make release` does, after it has uploaded the notarized disk image and Sparkle's signed feed. Until then, the app keeps offering the previous release. See [Releasing a notarized disk image](app.md#releasing-a-notarized-disk-image).

When two open pull requests use the same version, the second one to merge is not released. Raise the version in a new pull request to release both changes.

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
