# The app

"Browser Profile Splitter.app" sets everything up in a window. You need no Terminal for it.

The app is written in Swift and runs no scripts. It brings its own copies of `psplit`, `Launcher` and `LinkRouter`.

**Nobody has opened or clicked through the app on a real Mac yet.** Its logic has passed its tests. See [Project status](project-status.md).

## Get it

A disk image to download is not published yet. Build it yourself. You need Apple's command line tools for that.

```
make dmg
```

This writes two files in `dist/`.

- `Browser-Profile-Splitter-<version>.dmg`, the disk image.
- `Browser-Profile-Splitter-<version>.dmg.sha256`, its SHA-256 checksum.

Open the disk image and drag the app onto the Applications folder. The app works from any folder and under any name.

`make app` builds only the app, as `dist/Browser Profile Splitter.app`. `make test` runs the Swift tests.

## Open it the first time

The app is signed for no developer. This is called an ad hoc signature. It is not notarized by Apple. macOS shows no developer name for it.

An app you built yourself opens at once. A disk image you downloaded is blocked the first time.

These steps are not verified on a real Mac yet.

1. Open the app. macOS says it could not check the app. Click "Done".
2. Open System Settings, then Privacy & Security.
3. Scroll down to "Security".
4. Click "Open Anyway" next to the line about the blocked app.
5. Click "Open Anyway" again in the dialog, and give your password or fingerprint.

The exact words differ between macOS versions. On macOS 14, hold Control, click the app and choose "Open".

Only allow the app if you trust where the disk image came from. Compare the checksum, or build it yourself.

## The first screen

Without a profile, the app shows a welcome screen with two steps.

1. "Fetch Brave" downloads Brave from Brave's servers and checks it. A bar shows the download. "Cancel" stops it.
2. "Add Profile…" asks for a name and a colour. Then it sets the profile up and opens it.

"Skip" goes to the main window.

With a profile on the Mac, the app opens its main window at once. It takes over what the scripts or `psplit` set up. Nothing is installed again, and profile data is not touched.

## What macOS asks

- A "background item added" notice, when you turn on the daily check.
- A question to confirm the default browser, when you click "Make Default…".
- A question whether Brave Link Router may control Brave Browser, at the first link. Allow it.

## Profiles

The list shows each profile with its icon, its Brave version and whether it runs. An incomplete profile says what is missing.

| Button | What it does |
| --- | --- |
| "Open" | Opens the profile. A double click does the same. |
| "Add Profile…" | Sets up a new profile and opens it. |
| "Change Icon…" | Changes the colour, the label and the logo. |
| "Remove…" | Lists what goes and what is kept, then removes the profile. |

- The colour comes from the colour window of macOS.
- A logo comes from a PNG file or from a website. See [Icons and logos](icons.md).
- When data of an earlier profile with the same name is still there, the app offers "Use the data that is still there". Nothing inside that data is changed.
- An icon can only change while the profile is closed. For an open profile the button reads "Quit and Reopen". The app never quits a profile without that click.
- "Remove…" keeps the profile data. Turn on "Also delete the profile data" to remove it too. The app then asks once more, with a "Delete Data" button.

## Links

| Control | What it does |
| --- | --- |
| "Open links with Brave Link Router" | Installs the router in `~/Applications`, or removes it. |
| "Make Default…" | Asks macOS to make the router the default browser. macOS shows its own question. |
| "Time to choose a profile" | How long the switcher waits, from 0 to 5 seconds. "Off" hides the switcher. |
| "Profile to start when none was used before" | The profile the router starts when no Brave runs. |
| "Order in the switcher" | Drag a profile to move it. |

The app does not remove a router that is the default browser. Choose another default browser first. See [Link router and switcher](link-router.md).

## Updates

- The section shows the fetched Brave, the latest known version and the last check.
- "Check Now" asks Brave for the latest version. It changes nothing.
- "Update Now" downloads and checks a newer Brave. A bar shows the download. "Cancel" stops it.
- "Check for a new Brave every day" turns the daily check on or off. It is the same check as `psplit autoupdate on`.

See [Updates](updates.md) for what is checked.

## Installed parts

Some parts of this tool are copies outside the app: the launcher of each profile, the link router and the programs of the daily check.

So you can delete the app, and everything installed keeps working.

When a copy differs from the one in the app, a bar offers "Update Installed Parts". This happens after you get a newer app. It also happens for parts the scripts installed. One click replaces them with the app's copies.

## Advanced: uninstall

"Uninstall Everything…" lists every file and folder first. It removes the profile apps, the link router, the daily check and the fetched Brave.

- Profile data is kept. "Also delete the profile data" removes it too, after a second question.
- It stops while a profile or an update runs, and while the router is the default browser.
- The app itself stays. Drag it to the Trash afterwards.

See [Uninstall](uninstall.md) for what "removed" means.

## Where things are stored

The app stores nothing of its own. It uses the same places as the scripts and `psplit`.

| Place | What it holds |
| --- | --- |
| `~/Applications` | The app of each profile, and the link router. |
| `~/Library/Application Support/BraveProfiles/` | Profile data, app copies, the fetched Brave, icons, logs and settings. |
| `~/Library/LaunchAgents/local.brave-profiles.update.plist` | The daily check. |

See [Troubleshooting](troubleshooting.md#where-things-are) for each folder.

## For contributors

- The app is the `SplitterApp` target in `Sources/SplitterApp`. It only uses the public interface of `SplitterCore`.
- The `Makefile` is the only build entry. `packaging/Info.plist` is the template for the app's `Info.plist`.
- `psplit`, `Launcher` and `LinkRouter` sit in `Contents/MacOS`, next to the app's own program.
- `make app` signs the three programs first and the app last, all ad hoc.
- The version is one constant, `ProductVersion.text` in `SplitterCore`. `psplit --version`, the `Info.plist` and the About window show it.
- There is no app icon yet. Put one at `packaging/AppIcon.icns`. `make app` then copies it into the app.
