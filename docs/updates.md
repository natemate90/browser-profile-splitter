# Updates

The tool keeps one checked copy of Brave, called the master. No profile runs from it. Chrome is not fetched. See [Updates of Chrome](#updates-of-chrome).

1. The updater asks Brave for the latest stable version. It stops if the master is not older.
2. It downloads the disk image and checks it.
3. It copies the app out, checks the copy again and makes it the master.
4. Each profile takes the new version at its next start.

The launcher never downloads. It uses the newest of the master and the Brave in `/Applications`. A profile is never moved to an older Brave.

The Profiles list in the app shows which profiles wait for a new version. A closed one reads "Update ready". A running one reads "Running. Restart to update." See [Profiles](app.md#profiles).

A profile's copy of Brave starts with `--disable-brave-update`. This turns off Brave's own updater in the copy. That updater would replace the copy without the tool's checks, and the replaced copy loses the profile's icon.

A copy can also start without its launcher, for example from a Dock icon of the running app or for a Brave web app. Such a start has no switch, so Brave's own updater can replace the copy. The Profiles list in the app warns while a copy runs that was started this way. It also warns about such a Dock icon, and "Repair" makes it open the launcher.

The launcher puts a lost icon back at the next start of the profile.

- It makes a fresh copy of the app copy, checks its signature, sets the stored picture on it and puts it in place of the old one. The version stays the same.
- macOS was seen to refuse a write into an app copy that was opened before. So the icon is not set on the old copy.
- It does this only when that start took no update and nothing else runs from the copy.
- It looks again right before it swaps the copies. A profile that was started in between keeps its copy, and its icon comes back at a later start.
- It writes one line to `launcher.log`.
- A start by the link router puts no icon back. The router changes no app copy.

The Profiles list in the app says "Its icon is missing." until then. "Repair" there sets the icon at once for a profile that is closed. See [Profiles](app.md#profiles).

When the icon cannot be set again, the launcher says so once a day, and the profile starts as it is.

## Update now

In [the app](app.md#updates), open Updates. "Check Now" only asks for the latest version. "Update Now" downloads and checks it.

```
psplit update --check
psplit update
```

`psplit update --check` says what a run would do. It changes nothing.

## The daily check

In the app, turn on "Check for a new Brave every day". With `psplit`:

```
psplit autoupdate on
psplit autoupdate status
psplit autoupdate off
```

`psplit autoupdate on` does these things.

- It copies `psplit`, `Launcher` and `LinkRouter` to `~/Library/Application Support/BraveProfiles/bin/`. Each copy is compared with its original by SHA-256.
- It gives every launcher in `~/Applications` the `Launcher` program and signs that launcher ad hoc, for your Mac only.
- It writes `~/Library/LaunchAgents/local.brave-profiles.update.plist` and loads it.

macOS then runs `psplit update` at once, at 11:17 each day and at login. It shows a "background item added" notice. Login Items shows the job as `psplit`.

Run `psplit autoupdate on` again after you build a new `psplit`. `psplit profile renew` only gives the launchers the new `Launcher` program and signs them again.

`psplit autoupdate status` says if the daily check is on, and how the last check went. It also lists installed parts that differ from the `psplit` you run.

`psplit autoupdate off` stops the daily check. It changes nothing while an update runs. It removes the `bin` folder, the `notices` folder and the temp folder. The master, `update.log` and `update-status` stay. So the app and `psplit autoupdate status` still know the fetched Brave and the last check.

The `notices` folder holds the marks for message boxes already shown. Without it a message box can appear once more.

## What is checked

Every request uses HTTPS only, with time limits, a size limit and no redirects.

Signatures are checked through Apple's Security framework, inside the program. The requirement is fixed in the code. It names Apple's certificate chain, a Developer ID certificate and Brave's team id.

| Check | What must hold |
| --- | --- |
| Feed entry | The feed lists the announced version exactly once, with a valid build number and size. |
| Download address | It matches one fixed pattern on `updates-cdn.bravesoftware.com`. |
| Size | The file has exactly the size the feed gives. The limit is 1 GB. |
| Disk image signature | Signed by team `KL8N8XSYF4` and notarized by Apple. Checked before the image is opened. |
| App folder | A real folder named `Brave Browser.app`, not a link, that holds only `Contents`. |
| Gatekeeper | `spctl` accepts the app as notarized Developer ID software from that team. |
| Code signature | Valid, with all nested code, under Apple's root and Brave's Developer ID, and notarized. |
| Team id and bundle id | Exactly `KL8N8XSYF4` and `com.brave.Browser`. Both are fixed in the code. |
| Version | The app holds the announced version and build, and is newer than the master. |

The app checks run twice. First on the app inside the disk image, then on the copy.

Nothing that fails a check is installed. The old master stays in place.

## When an update fails

A failed update never blocks a profile from starting. The old copy starts.

A message box titled "Browser Profile Splitter" tells you about it, at most once a day.

- After a failed check, it appears at the next profile start.
- When Brave cannot be reached, it appears only after 3 days without a successful check.
- "The daily check for a new Brave is off" means what it says. Turn it on in the app, under Updates, or with `psplit autoupdate on`.
- The details are in `update.log`. See [Troubleshooting](troubleshooting.md#where-things-are).

## Updates of Chrome

The tool never downloads Chrome. Google's own updater updates the Google Chrome in `/Applications`. A Chrome profile takes that version at its next start, after the same checks as at its first copy.

A running copy of Chrome can tell Google's updater that it is the Chrome to update. The normal Chrome would then miss updates. Two things stop that.

- Each copy starts with `--disable-updater-scheduler`. Then the copy does not register itself on its own.
- Google's updater is pointed back at `/Applications/Google Chrome.app`. This runs at each start of a Chrome profile, after each new copy of Chrome, and in the daily check while a Chrome profile exists.

Opening `chrome://settings/help` in a copy still registers that copy. The next start of a Chrome profile or the next daily check points the updater back.

When the updater cannot be pointed back, the daily check warns in `update.log`. A profile start shows a message box about it, at most once a day.

To point it back, the tool runs Google's `ksadmin` with `--register`. It runs only `~/Library/Google/GoogleSoftwareUpdate/GoogleSoftwareUpdate.bundle/Contents/Helpers/ksadmin`. That file must be signed by Google, team `EQHXZ8M8AV`, as `ksadmin`. When Chrome or `ksadmin` is missing, nothing is changed and the log says so.

Seen on a test Mac with Chrome 158: a copy started this way left Google's updater on `/Applications`. After the updater was pointed at a copy by hand, `psplit update` pointed it back.

## Updates of this app

The app updates itself with [Sparkle](https://sparkle-project.org), the updater many Mac apps use. This is separate from the updates of Brave.

1. Once a day, Sparkle reads the feed at `https://github.com/natemate90/browser-profile-splitter/releases/latest/download/appcast.xml`. "Check Now" under "This app" and "Check for Updates…" in the app menu read it at once.
2. The feed must carry an EdDSA signature made with the project's private key. The public key is built into the app. A feed without a valid signature is always refused. Sparkle's fallback, which trusts such a feed after some days, is turned off.
3. When the feed names a newer version, Sparkle shows its window. Nothing is downloaded before you click "Install Update".
4. The disk image must match the signature in the feed. Sparkle checks this before it opens the disk image.
5. Sparkle replaces the app and opens the new version. The "Finish Update" bar then offers the new helpers.

- The feed only ever names a notarized disk image. A release is marked "latest" only after `make release` has uploaded that image and the feed. See [Releasing a notarized disk image](app.md#releasing-a-notarized-disk-image).
- Sparkle's window shows no release notes. They are on the releases page.
- Nothing is installed without a click. Sparkle's automatic install is turned off.
- Turn the daily check off in the app, under Updates, "This app".
- Versions up to 0.2.9 do not have Sparkle. Update them by hand once, to 0.3.0 or newer.

## An older setup

A daily check installed by the older shell scripts is taken over. `psplit autoupdate on` loads the new job first. Then it removes the old `brave-profile-update.sh` from the `BraveProfiles` folder.
