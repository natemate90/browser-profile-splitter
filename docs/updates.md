# Updates

`brave-profile-update.sh` keeps one checked copy of Brave, called the master. No profile runs from it.

1. The updater asks Brave for the latest stable version. It stops if the master is not older.
2. It downloads the disk image and checks it.
3. It copies the app out, checks the copy again and makes it the master.
4. Each profile takes the new version at its next start.

The launcher never downloads. It uses the newest of the master and the Brave in `/Applications`. A profile is never moved to an older Brave.

`./brave-profile-update.sh --check` says what a run would do. It changes nothing.

## The daily run

```
./brave-profile-update-install.sh
```

- It copies the updater to `~/Library/Application Support/BraveProfiles/`.
- It gives every launcher in `~/Applications` the current launch script.
- It writes `~/Library/LaunchAgents/local.brave-profiles.update.plist` and loads it.

macOS then runs the updater at once, at 11:17 each day and at login. It shows a "background item added" notice. That is expected.

Run the script again after you change the updater or the launch script.

### The same with `psplit`

`psplit` is the Swift program that will replace the scripts. Both exist for now. These three commands have only passed their tests.

```
psplit autoupdate on
psplit autoupdate status
psplit autoupdate off
```

`psplit autoupdate on` does these things.

- It copies `psplit`, `Launcher` and `LinkRouter` to `~/Library/Application Support/BraveProfiles/bin/`. Each copy is compared with its original by SHA-256.
- It writes the install time to `bin/installed-at`.
- It gives every launcher in `~/Applications` the `Launcher` program.
- It writes the same file in `~/Library/LaunchAgents`, with the same name and the same times, and loads it.
- The daily run is then `psplit update`. Login Items shows it as `psplit`.

It takes over a daily run that the script installed. The old `brave-profile-update.sh` in the `BraveProfiles` folder is removed once the new run is loaded.

Run `psplit autoupdate on` again after you get a new `psplit`. `psplit profile renew` only gives the launchers the new `Launcher` program.

`psplit autoupdate status` says if the daily run is on, and how the last check went. It also lists installed parts that differ from the `psplit` you run.

`psplit autoupdate off` stops the daily run. It changes nothing while an update runs. It removes the `bin` folder, the status files, the `notices` folder and the temp folder. The master and `update.log` stay.

The `notices` folder holds the marks for message boxes already shown. Without it a message box can appear once more.

`./brave-profile-update-uninstall.sh` removes the `notices` folder too.

## What is checked

Every request uses HTTPS only, with time limits, a size limit and no redirects.

| Check | What must hold |
| --- | --- |
| Feed entry | The feed lists the announced version exactly once, with a valid build number and size. |
| Download address | It matches one fixed pattern on `updates-cdn.bravesoftware.com`. |
| Size | The file has exactly the size the feed gives. The limit is 1 GB. |
| Disk image signature | Signed by team `KL8N8XSYF4` and notarized by Apple. Checked before the image is opened. |
| App folder | A real folder named `Brave Browser.app`, not a link. |
| Gatekeeper | `spctl` accepts the app as notarized Developer ID software from that team. |
| Code signature | `codesign --verify --deep` passes, with Apple's root and Brave's Developer ID. |
| Team id and bundle id | Exactly `KL8N8XSYF4` and `com.brave.Browser`. Both are fixed in the script. |
| Version | The app holds the announced version and is newer than the master. |

The app checks run twice. First on the app inside the disk image, then on the copy.

Nothing that fails a check is installed. The old master stays in place.

## When an update fails

A failed update never blocks a profile from starting. The old copy starts.

A message box titled "Brave profiles" tells you about it, at most once a day.

- After a failed check, it appears at the next profile start.
- When Brave cannot be reached, it appears only after 3 days without a successful check.
- "The Brave updater is missing" means the daily run has no program. Run `psplit autoupdate on`, or `./brave-profile-update-install.sh`.
- The details are in `update.log`. See [Troubleshooting](troubleshooting.md#where-things-are).
