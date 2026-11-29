# Updates

The tool keeps one checked copy of Brave, called the master. No profile runs from it.

1. The updater asks Brave for the latest stable version. It stops if the master is not older.
2. It downloads the disk image and checks it.
3. It copies the app out, checks the copy again and makes it the master.
4. Each profile takes the new version at its next start.

The launcher never downloads. It uses the newest of the master and the Brave in `/Applications`. A profile is never moved to an older Brave.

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
- It gives every launcher in `~/Applications` the `Launcher` program.
- It writes `~/Library/LaunchAgents/local.brave-profiles.update.plist` and loads it.

macOS then runs `psplit update` at once, at 11:17 each day and at login. It shows a "background item added" notice. Login Items shows the job as `psplit`.

Run `psplit autoupdate on` again after you build a new `psplit`. `psplit profile renew` only gives the launchers the new `Launcher` program.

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

A message box titled "Brave profiles" tells you about it, at most once a day.

- After a failed check, it appears at the next profile start.
- When Brave cannot be reached, it appears only after 3 days without a successful check.
- "The daily check for a new Brave is off" means what it says. Turn it on in the app, under Updates, or with `psplit autoupdate on`.
- The details are in `update.log`. See [Troubleshooting](troubleshooting.md#where-things-are).

## An older setup

A daily check installed by the older shell scripts is taken over. `psplit autoupdate on` loads the new job first. Then it removes the old `brave-profile-update.sh` from the `BraveProfiles` folder.
