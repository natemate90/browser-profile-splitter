# The app

"Browser Profile Splitter.app" sets everything up in a window. You need no Terminal for it.

The app brings its own copies of `psplit`, `Launcher` and `LinkRouter`. It runs no shell.

## What has been seen on a real Mac

The app was built with `make dmg` and opened on macOS 26.6, on a Mac with profiles already set up.

- Seen: the main window with the existing profiles, and the Links, Updates and Advanced panes.
- Seen: the "Update Installed Parts" button replaced the installed programs.
- Not yet seen: adding, changing and removing a profile, and uninstalling, through the app's sheets.
- Not yet seen: the list of rules and its sheet, and importing and exporting rules, in the Links pane.
- Seen: macOS blocks the first open of a downloaded copy and lists it under Privacy & Security. Not yet seen: the click on "Open Anyway" itself.

Those parts have only passed their tests. See [Project status](project-status.md).

## Get it

Download the newest disk image from the [releases page](https://github.com/natemate90/browser-profile-splitter/releases/latest). Open it and drag the app onto Applications.

You can also build it yourself. You need Apple's command line tools for that.

```
make dmg
```

This writes two files in `dist/`.

- `Browser-Profile-Splitter-<version>.dmg`, the disk image.
- `Browser-Profile-Splitter-<version>.dmg.sha256`, its SHA-256 checksum.

The disk image is for Macs with Apple Silicon only.

Open the disk image and drag the app onto the Applications folder. The app works from any folder and under any name.

`make app` builds only the app, as `dist/Browser Profile Splitter.app`. `make test` runs the Swift tests.

## Open it the first time

The app is signed for no developer. This is called an ad hoc signature. It is not notarized by Apple. macOS shows no developer name for it.

An app you built yourself opens at once. A disk image you downloaded is blocked the first time.

Steps 1 to 3 were seen on a test Mac. Steps 4 and 5 were not.

1. Open the app. macOS says it could not check the app. Click "Done".
2. Open System Settings, then Privacy & Security.
3. Scroll down to "Security".
4. Click "Open Anyway" next to the line about the blocked app.
5. Click "Open Anyway" again in the dialog, and give your password or fingerprint.

The exact words differ between macOS versions. On macOS 14, hold Control, click the app and choose "Open".

Only allow the app if you trust where the disk image came from. Compare the checksum, or build it yourself.

## The first screen

Without a profile, the app shows a welcome screen with three steps.

1. "Fetch Brave" downloads Brave from Brave's servers and checks it. A bar shows the download. "Cancel" stops it.
2. "Check for a new Brave every day" is on. Leave it on, or turn it off. Without the daily check, Brave gets no updates.
3. "New Profile…" asks for a name and a colour. Then it sets the profile up and opens it.

The daily check is turned on when you click "New Profile…". macOS then shows its "background item added" notice.

"Skip" goes to the main window.

With a profile on the Mac, the app opens its main window at once. It takes over what `psplit` or the older shell scripts set up. Nothing is installed again, and profile data is not touched.

## What macOS asks

- A "background item added" notice, when you turn on the daily check.
- A question to confirm the default browser, when you click "Make Default…".
- A question whether Brave Link Router may control Brave Browser, at the first link. Allow it.

## Profiles

The list shows each profile with its icon, its Brave version and whether it runs. An incomplete profile says what is missing.

| Button | Menu and keys | What it does |
| --- | --- | --- |
| "Open" | Profile, Command-O | Opens the profile. A double click does the same. |
| "New Profile…" | File, Command-N | Sets up a new profile and opens it. |
| "Change Icon…" | Profile, Command-I | Changes the colour, the label and the logo. |
| "Remove…" | Profile, Command-Delete | Lists what goes and what is kept, then removes the profile. |

The Delete key alone also starts "Remove…" for the selected profile.

- The colour comes from the colour window of macOS.
- A logo comes from a PNG file or from a website. See [Icons and logos](icons.md).
- When data of an earlier profile with the same name is still there, the app offers "Use the data that is still there". Nothing inside that data is changed.
- An icon can only change while the profile is closed. For an open profile named Work, the button reads "Quit and Reopen Brave Work". The app never quits a profile without that click.

### Removing and profile data

"Remove…" keeps the profile data. It holds logins, history and bookmarks.

1. Turn on "Also delete the profile data" to remove it too. The list then names each data folder with its size.
2. Type `delete` in the field below it. The button stays off until then.
3. Click "Remove and Delete Data".

Return and Escape both cancel in this sheet. The removal needs a click.

When something on the disk changed since the list was made, nothing is removed. The app shows the new list, and you type the word again.

## Links

| Control | What it does |
| --- | --- |
| "Install Brave Link Router" | Installs the router in `~/Applications`, or removes it. |
| "Make Default…" | Asks macOS to make the router the default browser. macOS shows its own question. |
| "Time to choose a profile" | How long the switcher waits, from 0 to 5 seconds. "Off" hides the switcher. |
| "Profile to start when none was used before" | The profile the router starts when no Brave runs. |
| "Order in the switcher" | Drag a profile, or select it and click "Move Up" or "Move Down". |
| "Rules" | Lists each site with its profiles. Use "Add…", "Edit…" and "Remove". Drag a rule, or select it and click "Move Up" or "Move Down". The list scrolls when it has more than ten rules. |
| "Rules as a CSV file" | "Import…" adds the rules in a CSV file at the end of the list. "Export…" saves all rules in a CSV file. See [Import and export rules](link-router.md#import-and-export-rules). |

The first matching rule wins. A rule with one profile skips the switcher. A rule with several profiles shows only those.

The sheet of a rule has a field for the site and a checkbox for each profile. The switcher shows them in the order you select them. A profile without its app copy or its data is marked "(missing)". The router leaves it out. It stays in the rule until you turn it off.

The rules are not changed or exported when their file holds a line that cannot be read, or when it changed after the app read it. See [Rules](link-router.md#rules).

The app does not remove a router that is the default browser. Choose another default browser first. See [Link router and switcher](link-router.md).

## Updates

- The pane shows the fetched Brave, the latest known version and the last check. Both versions are written as Brave shows them, for example 1.100.59.
- "Check Now" asks Brave for the latest version. It changes nothing. "Check for Updates…" in the app menu does the same.
- "Update Now" downloads and checks a newer Brave. A bar shows the download. "Cancel" stops it.
- "Check for a new Brave every day" turns the daily check on or off. It is the same check as `psplit autoupdate on`.
- The daily check cannot be turned off while an update runs.
- "Check for a new version of this app" is on at first. Its full web address is shown below it. When there is a newer version, a bar offers "Download", which opens the releases page. Turn it off to stop the check.

See [Updates](updates.md) for what is checked.

## One change at a time

The app runs one change at a time. While one runs, a bar at the bottom names it. Buttons that would start another change are off until it has finished.

"Refresh" in the View menu, Command-R, reads everything from the disk again. The Updates pane also reads the result of the last check again every few seconds while it is shown.

"Hide Sidebar" is in the View menu too.

## Installed parts

Some parts of this tool are copies outside the app: the launcher of each profile, the link router and the programs of the daily check.

So you can delete the app, and everything installed keeps working.

Each copy is written as a new file and compared with its original by SHA-256. A new file carries no download mark of macOS, so a copy starts even when the app came from a downloaded disk image.

When a copy differs from the one in the app, a bar offers "Update Installed Parts". This happens after you get a newer app. It also happens for parts the older shell scripts installed. One click replaces them with the app's copies.

## Advanced: uninstall

"Uninstall Everything…" lists every file and folder first. It removes the profile apps, the link router, the daily check and the fetched Brave.

- Profile data is kept, and so are the link settings. To remove both, turn on "Also delete the profile data and the link settings" and type `delete`.
- It stops while a profile or an update runs, and while the router is the default browser.
- The app itself stays. Drag it to the Trash afterwards.

See [Uninstall](uninstall.md) for what "removed" means.

## Where things are stored

The app uses the same places as `psplit`. The Advanced pane shows them.

| Place | What it holds |
| --- | --- |
| `~/Applications` | The app of each profile, and the link router. |
| `~/Library/Application Support/BraveProfiles/` | Profile data, app copies, the fetched Brave, icons, logs and settings. |
| `~/Library/LaunchAgents/local.brave-profiles.update.plist` | The daily check. |

macOS keeps two small things for the app itself, under the app's id `io.github.natemate90.browser-profile-splitter`.

- The size and place of the window, in `~/Library/Saved Application State/`.
- A preferences file in `~/Library/Preferences/`.

"Uninstall Everything…" does not remove these two. Delete them by hand if you want.

See [Troubleshooting](troubleshooting.md#where-things-are) for each folder.

## For contributors

- The app is the `SplitterApp` target in `Sources/SplitterApp`. It only uses the public interface of `SplitterCore`.
- `CoreAccess` holds the one place where the app reaches the core. `Plumbing` holds what every pane shares. Each feature has its own folder.
- The `Makefile` is the only build entry. `packaging/Info.plist` is the template for the app's `Info.plist`.
- `psplit`, `Launcher` and `LinkRouter` sit in `Contents/Helpers`. The app's own program sits in `Contents/MacOS`.
- `make app` signs the three programs first and the app last, all ad hoc.
- The version is one constant, `ProductVersion.text` in `SplitterCore`. `psplit --version`, the `Info.plist` and the About window show it.
- The app icon is `packaging/AppIcon.icns`. `make app` copies it into the app and names it in the `Info.plist`.
