# The app

"Browser Profile Splitter.app" sets everything up in a window. You need no Terminal for it.

The app brings its own copies of `psplit`, `Launcher` and `LinkRouter`. It runs no shell.

## What has been seen on a real Mac

The app was built with `make dmg` and opened on macOS 26.6, on a Mac with profiles already set up.

- Seen: the main window with the existing profiles, and the Links, Updates and Advanced panes.
- Seen: the "Finish Update" button, then called "Update Installed Parts", replaced the installed programs.
- Not yet seen: adding, changing and removing a profile, and uninstalling, through the app's sheets.
- Seen on a test Mac: adding, changing, dragging and removing rules, and importing and exporting them, in the Links pane.
- Seen on a test Mac: adding a Chrome profile, opening it and removing it, through the app's sheets.
- Seen: macOS blocks the first open of a downloaded copy and lists it under Privacy & Security. Not yet seen: the click on "Open Anyway" itself, and the first open of a notarized release.

The parts not yet seen have only passed their tests. See [Project status](project-status.md).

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

From version 0.2.9, the disk image on the releases page is signed with a Developer ID and notarized by Apple. macOS asks once whether to open an app from the internet. Click "Open".

An app you build yourself with `make dmg` is signed for no developer. This is called an ad hoc signature. It opens at once on the Mac that built it.

Releases up to 0.2.8 are signed ad hoc. macOS blocks them the first time. Steps 1 to 3 were seen on a test Mac. Steps 4 and 5 were not.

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

The list shows each profile with its icon, its browser and version, and its state. An incomplete profile says what is missing.

The list reads the disk again every three seconds while it is shown. A copy that is replaced faster than that goes straight to "Updated". The right side of a row shows the first of these that applies.

| The row says | What it means |
| --- | --- |
| "Updating…" | The profile's app copy is being replaced: by an update, by a change of its icon, or to put a lost icon back. |
| "Running. Restart to update." | The profile runs, and a newer version is ready. Quit it and open it again to take that version. |
| "Running" | The profile runs. |
| "Update ready" | A newer version is ready. The profile takes it at its next start. Hold the pointer over the text to see which version. |
| Nothing | The profile is closed, and no newer version is ready. |

An incomplete profile shows none of the update states, because it cannot be started.

A green tick and "Updated" stand in front of the state for one minute after the version of a profile rose. A profile that took an update at its start then reads "Updated" and "Running". The app does not store this. It is gone when the app quits.

A row says "Brave was started from its app copy without the launcher. It uses other data." while such a Brave runs. A Dock icon of the app copy can start one, and so can a Brave web app. That Brave does not use the profile's data, and its own updater is on. See [Updates](updates.md).

- "Repair" quits that Brave. It often has no window, so you cannot quit it yourself. Windows it does have are closed.
- The profile's own windows are not affected. The row can read "Running" at the same time.
- For a Chrome profile the text names Chrome.

A row says "Its icon is missing." when the profile's app copy shows the browser's own icon. The picture of the profile's icon is still stored. Brave's own updater can cause this when it replaces the copy. See [Updates](updates.md).

- The launcher sets the icon again at the next start of the profile.
- "Repair" sets it again at once for a closed profile. For an open one, click "Quit and Reopen".

A row says "The Dock icon opens the app copy, not the launcher." when the Dock holds an icon of the profile's app copy. That happens when you keep the running profile in the Dock. Such an icon starts the copy with your regular Brave data, and Brave's own updater is on. See [Updates](updates.md).

"Repair" then fixes that icon, also while the profile is open. It does not when the launcher or the app copy is missing. It has three effects.

- The Dock icon is swapped for one of the launcher, in the same place.
- When the Dock already has the launcher, the icon of the copy is only removed.
- The Dock restarts, so it disappears for a moment. Open apps keep running.

The app writes the old and the new address of the icon to `launcher.log` first. It changes no other Dock icon and no other Dock setting.

| Button | Menu and keys | What it does |
| --- | --- | --- |
| "Open" | Profile, Command-O | Opens the profile. A double click does the same. |
| "New Profile…" | File, Command-N | Sets up a new profile and opens it. |
| "Change Icon…" | Profile, Command-I | Changes the colour, the label and the logo. |
| "Update" | Profile | Shows on a closed profile with "Update ready". Replaces its app copy with the newer version, without opening the profile. It first quits a browser that runs from the copy without the launcher. |
| "Quit and Reopen" | Profile | Shows on an open profile that waits for an update or misses its icon. Quits it and opens it again. It also quits a browser that runs from the copy without the launcher. |
| "Repair" | Profile | Quits a browser that runs from the app copy without the launcher. Makes a Dock icon of the profile's app copy open the launcher. For a closed profile whose icon is missing, it also replaces the app copy with a copy of itself that carries the stored icon. It does the same when nothing is wrong. The version stays. |
| "Remove…" | Profile, Command-Delete | Lists what goes and what is kept, then removes the profile. |

The Delete key alone also starts "Remove…" for the selected profile.

- The colour comes from the colour window of macOS.
- A logo comes from a PNG or SVG file, or from a website. See [Icons and logos](icons.md).
- When data of an earlier profile with the same name is still there, the app offers "Use the data that is still there". Nothing inside that data is changed.
- An icon can only change while the profile is closed. For an open profile named Work, the button reads "Quit and Reopen Brave Work". The app never quits a profile without a click on such a button.
- A row with a warning that "Repair" can fix has its own "Repair" button under the warning. It needs no selected row.
- "Repair" does only what the row warns about. Without a warning it sets the icon of a closed profile again. Hold the pointer over it to read what it will do.
- "Repair" sets no icon while the profile is open. The row then says to quit it and open it again. That start puts the icon back.
- "Repair" sets no icon when no picture is stored for the profile.
- "Repair" is greyed out when it can do nothing for the profile.

### Chrome profiles

"New Profile…" shows a choice between Brave and Chrome when Google Chrome is in `/Applications`. It is offered when the signature of that Chrome names Google's team `EQHXZ8M8AV` and `com.google.Chrome`. The full signature check runs when the copy is made.

- A Chrome profile copies that Chrome. Its launcher is named, for example, `Chrome Work.app`.
- The app never downloads Chrome. Google's own updater keeps the Chrome in `/Applications` up to date.
- A profile takes a newer Chrome from `/Applications` at its next start.
- Each copy starts with `--disable-updater-scheduler`, so it does not take over Google's updater.
- Each copy starts with `--no-first-run`, so Chrome shows no welcome dialog.
- Chrome profiles have no link rules yet. The link router and the switcher leave them out.
- Each profile name is used by one browser only.

Seen on a test Mac with Chrome 158: the copy kept Google's signature with its own icon, and showed that icon in the Dock. Google's updater still updated the Chrome in `/Applications`. See [Updates of Chrome](updates.md#updates-of-chrome).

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
| "Rules" | Lists each site with a button for each profile. Change a rule in its own row. The empty row at the bottom is for a new rule. A long list scrolls. See [Change the rules](#change-the-rules). |
| "Rules as a CSV file" | "Import…" adds the rules in a CSV file at the end of the list. "Export…" saves all rules in a CSV file. See [Import and export rules](link-router.md#import-and-export-rules). |

The first matching rule wins. A rule with one profile skips the switcher. A rule with several profiles shows only those.

The app does not remove a router that is the default browser. Choose another default browser first. See [Link router and switcher](link-router.md).

### Change the rules

| To do this | Do this |
| --- | --- |
| Add a rule | Click in the empty row, type the site and click a profile. |
| Change the profiles | Click a profile to turn it on or off. |
| Change the site | Type in its field and press Return, or click in another field. |
| Remove a rule | Click the minus button in its row. "Undo" in the Edit menu puts it back. If that fails, the app says why, and you can use "Undo" again. There is no "Redo" for this. |
| Move a rule | Drag it by the three lines. A drag that starts in the site field does not move the rule. Or right-click the three lines and choose "Move Up" or "Move Down". VoiceOver has both as actions of the three lines. |

Each change is saved at once. There is no "Save" button.

- A profile that is on has an outline and a mark. With several profiles, the mark is a number. The switcher shows them in that order. A profile you turn on comes last.
- Hold the pointer on a profile to see its name. A profile without an icon shows two letters of its name.
- The only profile of a rule cannot be turned off. Turn on another one first.
- A profile without its app copy or its data is shown with its name and "(missing)". The router leaves it out. It stays in the rule until you turn it off.

A site is saved when you press Return, leave its field or click a profile in its row. A click on a profile saves the site and the profile together.

- A site that is not valid is explained below its row. The stored rule stays as it was, and clicks on its profiles change nothing until the site is valid.
- An empty site never removes a rule.
- Escape brings the stored site back. So does "Restore" next to the message. In a new row, Escape clears the site and the profiles.
- In a new row, you can also click the profiles first. Nothing is stored until there is a valid site and a profile.
- Only leaving the field saves a typed site when you go to another pane. If it is not saved, it stays in its row, with a message when you come back.
- Quitting or closing the window does not save a typed site by itself. What is not saved by then is lost, and the stored rule stays as it was.
- Moving, removing, importing and exporting leave text you typed in other rows alone. An export holds only the stored rules.

The rules are not changed or exported when their file holds a line that cannot be read, or when it changed after the app read it. The list then shows what is stored. Changes you made before the list was read again are not made. The app says why. What you typed stays in its row. Profiles you clicked earlier in a new row stay selected. If that rule is gone, the text moves to a new row below the rules. See [Rules](link-router.md#rules).

## Updates

- The pane shows the fetched Brave, the latest known version and the last check. Both versions are written as Brave shows them, for example 1.100.59.
- "Check Now" asks Brave for the latest version. It changes nothing.
- "Update Now" downloads and checks a newer Brave. A bar shows the download. "Cancel" stops it.
- "Check for a new Brave every day" turns the daily check on or off. It is the same check as `psplit autoupdate on`.
- The daily check cannot be turned off while an update runs.

Under "This app", the pane covers the app itself. It updates itself with Sparkle.

- "Check for a new version of this app every day" is on at first. The address it asks is shown below it.
- "Check Now" there, and "Check for Updates…" in the app menu, check at once.
- A newer version opens Sparkle's window with "Install Update", "Remind Me Later" and "Skip This Version".
- "Install Update" downloads the new version, checks its signature, replaces the app and opens it again. Nothing is installed without that click.
- When a change is still running, the app asks before it quits for the update.
- After the update, the "Finish Update" bar offers the new helpers. See [Installed parts](#installed-parts).
- Versions up to 0.2.9 cannot update themselves. Download 0.3.0 or newer by hand once.

See [Updates](updates.md) for what is checked, and [Updates of this app](updates.md#updates-of-this-app).

## One change at a time

The app runs one change at a time. While one runs, a bar at the bottom names it. Buttons that would start another change are off until it has finished.

"Refresh" in the View menu, Command-R, reads everything from the disk again. The Updates pane also reads the result of the last check again every few seconds while it is shown. The Profiles list reads the profiles again every three seconds while it is shown.

"Hide Sidebar" is in the View menu too.

## Installed parts

Some parts of this tool are copies outside the app: the launcher of each profile, the link router and the programs of the daily check.

So you can delete the app, and everything installed keeps working.

Each copy is written as a new file and compared with its original by SHA-256. A new file carries no download mark of macOS, so a copy starts even when the app came from a downloaded disk image.

The router and the launchers are then signed ad hoc on your Mac. Without that, macOS calls a launcher damaged when it first opens.

When a copy differs from the one in the app, or a launcher lacks its signature, a bar offers "Finish Update". This happens after you get a newer app. It also happens for parts the older shell scripts installed. One click replaces them with the app's copies.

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

macOS and Sparkle keep a few small things for the app itself, under the app's id `io.github.natemate90.browser-profile-splitter`.

- The size and place of the window, in `~/Library/Saved Application State/`.
- A preferences file in `~/Library/Preferences/`. Sparkle keeps its settings there too, such as the time of the last check.
- A downloaded update, in `~/Library/Caches/`, until Sparkle has installed it. This place was not yet seen on a Mac.

"Uninstall Everything…" does not remove these. Delete them by hand if you want.

See [Troubleshooting](troubleshooting.md#where-things-are) for each folder.

## For contributors

- The app is the `SplitterApp` target in `Sources/SplitterApp`. It only uses the public interface of `SplitterCore`.
- `CoreAccess` holds the one place where the app reaches the core. `Plumbing` holds what every pane shares. Each feature has its own folder.
- The `Makefile` is the only build entry. `packaging/Info.plist` is the template for the app's `Info.plist`.
- `psplit`, `Launcher` and `LinkRouter` sit in `Contents/Helpers`. The app's own program sits in `Contents/MacOS`.
- Sparkle, the updater, sits in `Contents/Frameworks`. Only `SplitterApp` links it. The helpers carry no third-party code.
- `Package.swift` pins Sparkle to one exact version, and `Package.resolved` holds the same one. `make lint` checks both. SwiftPM checks the framework's SHA-256 when it downloads it.
- `make app` copies `Sparkle.framework` with `ditto`, which keeps its links. It removes Sparkle's XPC services, which only sandboxed apps use. It copies Sparkle's licence to `Contents/Resources/Sparkle-LICENSE.txt`.
- `make app` signs Sparkle's `Autoupdate` and `Updater.app` first, then the framework, then the three programs, and the app last. It does not sign with `--deep`. It verifies the whole app with `--deep` at the end. It signs ad hoc, unless `SIGN_IDENTITY` names a Developer ID certificate in the keychain. Then it also turns on the hardened runtime and adds a secure timestamp, as notarization requires.
- The version is one constant, `ProductVersion.text` in `SplitterCore`. `psplit --version`, the `Info.plist` and the About window show it.
- The app icon is `packaging/AppIcon.icns`. `make app` copies it into the app and names it in the `Info.plist`.

## Releasing a notarized disk image

GitHub builds an ad hoc disk image for each merge into `main` and publishes it as a release. That release is not marked "latest". The maintainer then replaces the disk image with a notarized one and adds Sparkle's feed. This runs on a Mac that holds the Developer ID certificate and Sparkle's private key.

The `Makefile` reads two environment variables. Their values stay out of the repository.

- `SIGN_IDENTITY`: the full name of the "Developer ID Application" certificate, as `security find-identity -v -p codesigning` shows it.
- `NOTARY_PROFILE`: the name given to `xcrun notarytool store-credentials`. The Apple ID and its app-specific password stay in the keychain.

Sparkle's private key sits in the login keychain. Sparkle's `generate_keys` made it once and printed the public key, which is `SUPublicEDKey` in `packaging/Info.plist`. After `make build`, the tool is at `.build/artifacts/sparkle/Sparkle/bin/generate_keys`. Keep one offline export of the key, made with `generate_keys -x`. Without the key, no new feed can be signed, and every user has to update by hand once.

1. Wait until GitHub has published the release for the merge.
2. Check out that commit in a clean working copy.
3. Run `make release`.

`make release` stops unless the working copy is clean and sits on the release's tag. It also stops when the release is not the newest one, or already holds `appcast.xml`.

1. It builds and signs the app, signs the disk image, and has Apple notarize it. It staples Apple's ticket to the disk image and checks it with `spctl`.
2. `make appcast` writes `dist/appcast/appcast.xml` with Sparkle's `generate_appcast`. The feed names only this disk image. It is signed with the private key, and `sign_update --verify` checks that signature.
3. It replaces the disk image and its checksum on the GitHub release. Then it uploads the feed.
4. It downloads the disk image and the feed again and compares them with the files in `dist/`.
5. Last, it marks the release as "latest".

Sparkle reads the feed at `https://github.com/natemate90/browser-profile-splitter/releases/latest/download/appcast.xml`. So an app sees a new version only once its release is marked "latest".

When `make release` fails before the feed upload, run it again. After the feed upload it refuses. A second notarization would change the disk image that the signed feed names.

`make notarized-dmg` signs and notarizes the disk image without the checks and the uploads.
