# Browser Profile Splitter: manual

The full reference. The short introduction is in the [README](../README.md).

> **Unofficial. Use at your own risk.**
> Browser Profile Splitter is not made, endorsed or supported by Brave Software, Inc. or Apple Inc.
> It copies and changes app bundles, downloads software and handles browser data on your Mac.
> It comes with no warranty and no liability. Read the [Disclaimer](#disclaimer) before you use it.

The tool separates profiles into apps. It is not a security sandbox.

## Contents

- [What it is](#what-it-is)
- [Features](#features)
- [Project status](#project-status)
- [Requirements](#requirements)
- [Install and quick start](#install-and-quick-start)
- [Daily use](#daily-use)
- [Icons and logos](#icons-and-logos)
- [Updates](#updates)
- [Link router and switcher](#link-router-and-switcher)
- [Configuration files](#configuration-files)
- [Uninstall](#uninstall)
- [How it works](#how-it-works)
- [Security model](#security-model)
- [Privacy](#privacy)
- [Troubleshooting](#troubleshooting)
- [Known limitations](#known-limitations)
- [FAQ](#faq)
- [Tests](#tests)
- [Planned](#planned)
- [Contributing](#contributing)
- [Support the author](#support-the-author)
- [Licence](#licence)
- [Disclaimer](#disclaimer)

## What it is

Brave shows all its profiles as one app. Command-Tab and the Dock cannot tell them apart.

Browser Profile Splitter gives each profile its own copy of the Brave app and its own data folder. Each profile then has its own entry in Command-Tab and the Dock, with its own icon.

It is a set of shell scripts and two small Swift programs. Everything stays inside your home folder.

## Features

- One app per profile, for example "Brave Work" and "Brave Personal".
- A recoloured icon per profile, with a short label or a logo you supply.
- A launcher per profile that brings its copy up to date before it starts.
- An updater that downloads Brave from Brave's own servers and checks it before use.
- A link router that opens links from other apps in the profile you used last.
- A switcher panel with number keys and a countdown, for choosing another profile.
- Scripts that remove one profile or everything.
- No `sudo`. Every script refuses to run as root.

## Project status

This is an early project. Some parts have been seen working in real use. Others have only passed their tests.

Seen working in real use, on macOS 26 with Apple Silicon.

- Each profile shows under its own name in Command-Tab.
- The recoloured icon shows, with a label or with a logo.
- A replaced app copy keeps its data, its icon and its browser sync.
- The real download from the vendor passes every verification check.
- The daily background run installs and completes a check.
- The link router, set as default browser, delivers links to the profile used last.
- The switcher panel appears, and its countdown opens the link in the default profile.
- The switcher starts a profile that is not running.

Seen to fail.

- A new profile started from a copy of an existing profile folder could not read the browser's sync key.
- Start with an empty profile and join the sync chain inside it. That works.

Not yet seen in real use.

- An actual new browser version passing through the updater to the profiles.
- The message boxes about failures and ready updates.
- The switcher's number keys, Escape and the pause under the pointer.
- The one-command setup, `brave-profile-new.sh`.
- The colour window.
- The download progress bar.
- Removing one profile, and the full uninstall.
- Any macOS version other than 26.
- Any Intel Mac.

The one-command setup, the colour window, the progress bar and both removal scripts pass their tests. Those tests use fake folders only. See [Tests](#tests).

## Requirements

- A Mac with Apple Silicon. The updater stops on Intel Macs. The other scripts have not been run on one.
- macOS 14 or later for the link router. The other scripts name no minimum version.
- Only macOS 26 has been seen in real use.
- The Xcode Command Line Tools, for the icon tool and the link router. Both are built with `swiftc`.
- About 500 MB of disk space per profile, plus the profile data.
- At least 3 GB of free disk space for each update download.
- A standard home folder, directly inside the system's users folder. The daily-run scripts stop otherwise.

Install the Command Line Tools with this command.

```
xcode-select --install
```

Brave does not have to be installed in `/Applications`. The updater can fetch it. See [Updates](#updates).

Everything else the scripts call ships with macOS: `bash`, `codesign`, `spctl`, `curl`, `hdiutil`, `xmllint`, `plutil`, `lockf`, `ditto`, `sips`, `iconutil`, `osascript` and `launchctl`.

## Install and quick start

Read the scripts before you run them. They change files on your Mac.

1. Get the code.

   ```
   git clone https://github.com/natemate90/browser-profile-splitter
   cd browser-profile-splitter
   ```

2. See what the updater would do. This changes nothing.

   ```
   ./brave-profile-update.sh --check
   ```

3. Fetch Brave. Skip this step if Brave is already in `/Applications`.

   ```
   ./brave-profile-update.sh
   ```

4. Set up a profile with an empty data folder.

   ```
   ./brave-profile-install.sh Work
   ```

5. Give it a colour and a label.

   ```
   ./brave-profile-icon.sh Work "#3366CC" Work
   ```

6. Install the daily update run.

   ```
   ./brave-profile-update-install.sh
   ```

7. Install the link router. This step is optional.

   ```
   ./router/install.sh
   ```

8. Start the profile.

   ```
   open "$HOME/Applications/Brave Work.app"
   ```

9. In the new Brave window, open Settings, then Sync. Join your sync chain with your sync code.

Set up one profile first. Check that it works before you add more.

### One command for steps 4, 5 and 8

`brave-profile-new.sh` runs the installer and the icon script, then opens the profile. It passes its tests but has not been seen in real use yet.

```
./brave-profile-new.sh
```

Without options it asks for the name, the colour, a logo and a label. Then it lists what it will set up and asks you to type `yes`.

```
./brave-profile-new.sh --name Work --colour "#3366CC" --yes
```

| Option | What it does |
| --- | --- |
| `--name <Name>` | The profile name. |
| `--colour <#hex>` | The icon colour. `--color` works too. |
| `--logo <path or address>` | A PNG file or a website address. See [Icons and logos](#icons-and-logos). |
| `--label <text>` | The label on the icon. The default is the first 12 characters of the name. |
| `--yes` | Asks no question about the logo or the label, and skips the final `yes`. |

- It always makes an empty data folder. It cannot copy an existing profile.
- It stops if a profile with that name already exists.
- Outside a terminal it needs `--name`, `--colour` and `--yes`.
- At the colour question, Enter opens the colour window of macOS.
- If the icon cannot be made, the profile is still set up. It then has Brave's own icon.

### Profile names

A name may hold letters, digits, spaces and dashes. It must start with a letter or digit. The limit is 31 characters.

Quote a name with a space in it.

```
./brave-profile-install.sh "Client A"
```

### Copy an existing profile

**This has been seen to fail.** The copied profile could not read Brave's sync key. Use an empty profile and join your sync chain inside it. That works.

The installer can still copy a profile of your regular Brave. Quit Brave first.

```
./brave-profile-install.sh Personal "Profile 1"
```

The second argument is the profile's folder name. It must be `Default` or look like `Profile 1`.

The original profile is only read. It stays where it is.

### What the installer refuses

The installer stops if the app copy, the data folder or the launcher already exists. It never overwrites.

## Daily use

Start a profile with its launcher in `~/Applications`, for example `Brave Work.app`. Finder, Spotlight and the Dock all work.

- Always use the launcher. The app copy started on its own opens your regular Brave data.
- The launcher of a running profile brings that profile to the front.
- A profile takes a new Brave version at its next start. Quit and reopen it to update.
- A message box titled "Brave profiles" tells you when an update failed or a running profile is behind.
- The same failure message appears at most once a day.

The message boxes have not been seen in real use yet.

The launcher itself has no Dock icon and no Command-Tab entry. Only the Brave copy shows there.

## Icons and logos

```
./brave-profile-icon.sh <Name> [#colour] [label]
```

- The profile must exist and must not be running.
- The colour is six hex digits, for example `#3366CC`. Quote it in the shell.
- Without a colour, the colour window of macOS opens. That needs a terminal.
- The colour window starts at the profile's last colour.
- The label holds letters, digits, spaces and dashes, 12 characters at most.
- Without a label, the profile name is used. A name over 12 characters then needs a label.

The first run builds a small Swift tool. That takes a few seconds.

The script then replaces the app copy with a fresh one that carries the new icon. The profile data is not touched.

The colour window has not been seen in real use yet.

### A logo of your own

Put a PNG at this path. Each side may be 4096 pixels at most.

```
~/Library/Application Support/BraveProfiles/logos/<Name>.png
```

Then run `brave-profile-icon.sh` again for that profile. The logo is drawn at the bottom right, and the label is left out.

To go back to the label, delete the PNG and run the script again.

Browser Profile Splitter ships no logos. You alone are responsible for any logo you add. See [Not affiliated](#not-affiliated).

### A logo through `brave-profile-new.sh`

The `--logo` option and the logo question take a PNG file or a website address.

```
./brave-profile-new.sh --name Work --colour "#3366CC" --logo example.com
```

A file must be a PNG of 20 MB at most. It is stored at the path above.

A website address is handled like this.

- Only `https` is used. An address that starts with `http://` is refused.
- The script reads the page, its icon links and its web manifest. It also tries `/apple-touch-icon.png`.
- It stays on the site you name and its subdomains. It follows at most 3 redirects, and only inside that site.
- It downloads at most 8 icons and keeps the largest square PNG of at least 128 pixels.
- The size limits are 5 MB for the page, 256 KB for the manifest and 3 MB per icon.
- If no such icon is found, the profile gets the label instead.

A logo that is already at the path above is used as it is. `--logo` is then refused.

A company's logo belongs to that company. Check that you may use it. See [Privacy](#privacy) for the requests this makes.

## Updates

`brave-profile-update.sh` keeps one checked copy of Brave, called the master. No profile runs from the master. It is only a source for copies.

1. The updater asks Brave for the latest stable version.
2. It stops if the master is not older than that version.
3. It downloads the disk image and checks it.
4. It copies the app out, checks the copy again and makes it the master.
5. Each profile takes the new version from the master at its next start.

The launcher never downloads. It uses the newest of the master and the Brave in `/Applications`.

Only a higher version triggers an update. A profile is never moved to an older Brave.

The first download has been seen in real use. A new Brave version passing through to the profiles has not. See [Project status](#project-status).

### Run it by hand

```
./brave-profile-update.sh --check
./brave-profile-update.sh
```

`--check` asks Brave and says what a real run would do. It changes nothing and writes no file.

In a terminal, the download shows a progress bar.

### The daily run

```
./brave-profile-update-install.sh
```

This script does four things.

1. It copies the updater to `~/Library/Application Support/BraveProfiles/brave-profile-update.sh`.
2. It gives every launcher in `~/Applications` the current launch script.
3. It writes `~/Library/LaunchAgents/local.brave-profiles.update.plist`.
4. It loads that file. macOS then runs the updater at once, at 11:17 each day and at login.

macOS shows a "background item added" notice. That is expected.

A profile start also asks for a check when the last one is over 24 hours old.

Run the script again after you change the updater or the launch script.

### What is checked

Every request of the updater uses HTTPS only, TLS 1.2 or newer, time limits, a size limit and no redirects.

| Check | What must hold |
| --- | --- |
| Version text | Three numbers with dots, nothing else. |
| Feed entry | The feed lists the announced version exactly once, with a valid build number and size. |
| Download address | It matches one fixed pattern on `updates-cdn.bravesoftware.com` and holds the build number from the feed. |
| Size | The file has exactly the size the feed gives. The limit is 1 GB. |
| Disk image signature | Signed by team `KL8N8XSYF4` and notarized by Apple. Checked before the image is opened. |
| App folder | A real folder named `Brave Browser.app`, not a link. |
| Gatekeeper | `spctl` accepts the app as notarized Developer ID software from that team. |
| Code signature | `codesign --verify --deep` passes. |
| Signing requirement | Apple's root, Brave's Developer ID, the fixed bundle id and Apple's notarization. |
| Team id | Exactly `KL8N8XSYF4`. |
| Bundle id | Exactly `com.brave.Browser`, in the `Info.plist` and in the signature. |
| Version | The app holds the announced version and build number. |
| No downgrade | The app is newer than the current master. |

The app checks run twice. First on the app inside the disk image, then on the copy.

Nothing that fails a check is installed. The old master stays in place.

The team id and the bundle id are fixed in the script. They are never read from the download.

A real download from Brave has passed every one of these checks. The refusals have been tested with fake apps only. See [Tests](#tests).

### When an update fails

| Kind | In `update-status` | When a message box appears |
| --- | --- | --- |
| A check failed, or a step on your Mac failed | `last_result=failed` | At the next profile start. |
| Brave could not be reached | `last_result=network` | Only when no check has succeeded for 3 days. |

Each request is tried four times. The waits between tries are 5, 15 and 45 seconds.

A failed update never blocks a profile from starting. The old copy starts.

## Link router and switcher

"Brave Link Router" is a small app without a window. Set it as your default browser. It then passes each clicked link to a Brave profile.

### Install

```
./router/install.sh
```

The script builds `router/main.swift`, puts the app in `~/Applications/Brave Link Router.app` and signs it for your Mac only.

Then make it the default browser.

1. Quit System Settings if it is open, then open it again.
2. Go to Desktop & Dock, then "Default web browser".
3. Choose "Brave Link Router" and confirm the dialog.
4. Click a link in another app.
5. macOS may ask once if the router may control Brave Browser. Allow it.
6. Read the result of the click in `router/last-click`. See [Troubleshooting](#troubleshooting).

A refusal in step 5 is not fatal. The router then starts the copy again with the link, and Brave passes it on.

Change that answer later under Privacy & Security, then Automation.

### Which profile gets the link

With a Brave running, the router picks in this order.

1. The Brave you brought to the front last, while the router was running.
2. The only running Brave, if there is just one.
3. The frontmost Brave that macOS reports.
4. The running copy named in the router's `last-used` file.
5. The first running Brave that macOS lists.

With no Brave running, it starts one in this order.

1. The copy named in `last-used`.
2. The copy named in `default-copy`, a file you may create.
3. The regular Brave in `/Applications`.

If none is found, the link is dropped and logged as `failed-no-brave-found`.

The router accepts only `http`, `https` and `file` links. Anything else is dropped and logged.

### The switcher

A small panel appears when a link is clicked and more than one Brave is running. It sits in the middle of the screen that holds the pointer.

- It lists your profiles with a number, an icon and a name. Profiles that are not running are listed too.
- The Brave you used last has a coloured frame. It is the default.
- A bar runs out in five seconds. Then the link opens in the default.
- A small "Buy me a coffee" link sits under the hint. A click on it opens your link in the default, and the author's donation page next to it.
- The countdown pauses while the pointer is over the panel, once you have moved it.
- More links that arrive meanwhile wait and open in the same profile.
- A chosen profile that is not running is started with the link.

| Key | What happens |
| --- | --- |
| `1` to `9` | The link opens in the profile with that number. The number pad works too. |
| Return, Enter or Space | The link opens in the default at once. |
| Escape | The link is not opened. The app you were in gets the keyboard back. |
| A click on an entry | The link opens in that profile. |
| Any other key | Nothing. |

Keys pressed with Command, Control or Option are ignored. A click counts only after the double-click time of macOS has passed.

Profiles are sorted by name, and the first nine get a number. The regular Brave is listed only while it runs.

The panel, its countdown and starting a stopped profile have been seen in real use. The number keys, Escape and the pause under the pointer have not.

## Configuration files

All files are optional. Each is read at every click or run, so no rebuild is needed.

| File | What it holds |
| --- | --- |
| `router/default-copy` | One profile name, for example `Work`. Used when no Brave runs and `last-used` names none. |
| `router/order` | One profile name per line. These come first in the switcher, in this order. |
| `router/switcher-seconds` | One number from `0` to `5`, for example `1.5`. `0` switches the panel off. Without the file it is `5`. |
| `logos/<Name>.png` | A PNG drawn on that profile's icon. |

All paths are inside `~/Library/Application Support/BraveProfiles/`.

You create the three router files yourself. A logo is put there by you or by `brave-profile-new.sh`.

A missing, unreadable or out-of-range `switcher-seconds` means five seconds. A name in `order` that matches no profile is skipped.

Switch the panel off with this command.

```
printf '0\n' > "$HOME/Library/Application Support/BraveProfiles/router/switcher-seconds"
```

## Uninstall

Both uninstall scripts list what they will do, then ask you to type `yes`. Nothing changes before that.

Add `--dry-run` to see the list only.

Both scripts need a terminal for their questions. They pass their tests but have not been seen in real use yet.

### Remove one profile

Quit the profile first. The script stops while it runs.

```
./brave-profile-remove.sh Work --dry-run
./brave-profile-remove.sh Work
```

This removes the launcher, the app copy, the icon picture, the stored colour and the logo of that profile. Old copies of that profile's app go too.

The data folder is kept. It holds the profile's logins, history and bookmarks.

```
./brave-profile-remove.sh Work --delete-data
```

With `--delete-data` the data folder goes too. The script asks you to type `delete` first.

### Remove everything

1. Quit every profile.
2. Open System Settings, then Desktop & Dock.
3. Set "Default web browser" to another browser.
4. Run the script.

   ```
   ./brave-profile-uninstall-all.sh --dry-run
   ./brave-profile-uninstall-all.sh
   ```

The script stops while a profile runs, an update runs, or the router is still the default browser.

It also stops while the router runs. It then prints the command that quits the router.

If it cannot read the default browser, it asks you to type `yes` once more to confirm it.

It removes these things.

- The daily update run, the installed updater, its status files and its temp folder.
- The link router and its `router` folder, with `order`, `switcher-seconds` and `default-copy`.
- Every launcher made by the installer.
- The app copies, the master, the icons, the logos, the built icon tool and the logs.

Profile data is kept unless you add `--delete-data`.

```
./brave-profile-uninstall-all.sh --delete-data
```

### What "removed" means

- Most items are moved to the Trash under a name that starts with `BraveProfiles`.
- An item the Trash does not take is deleted for good.
- The daily run, the installed updater, its status files and the router app are deleted for good.
- Empty the Trash to free the disk space.

Anything the scripts did not make is left alone and listed. The regular Brave and its data are never touched.

Deleted profile data cannot be brought back once the Trash is empty. Make a backup first if you need any of it.

### Remove single parts

Remove only the link router and its `router` folder. Change the default browser first. This script does not check it.

```
./router/uninstall.sh
```

Remove only the daily run. The master and `update.log` stay.

```
./brave-profile-update-uninstall.sh
```

## How it works

Each profile has three parts.

- **The launcher** is a minimal app in `~/Applications`. It holds one shell script and the profile name.
- **The app copy** is a full copy of the Brave app under a different folder name.
- **The data folder** is passed to Brave with `--user-data-dir`.

The launcher compares the copy with the master and the Brave in `/Applications`. If one is newer, it makes a fresh copy, checks its signature and swaps it in. Then it starts the copy with `open -n`.

| What | Where |
| --- | --- |
| Launchers and the link router | `~/Applications/` |
| App copies | `~/Library/Application Support/BraveProfiles/apps.noindex/` |
| Profile data | `~/Library/Application Support/BraveProfiles/data/<Name>/` |
| Master Brave app | `~/Library/Application Support/BraveProfiles/master.noindex/Brave Browser.app` |
| Installed updater | `~/Library/Application Support/BraveProfiles/brave-profile-update.sh` |
| Background job | `~/Library/LaunchAgents/local.brave-profiles.update.plist` |
| Icon pictures and stored colours | `~/Library/Application Support/BraveProfiles/icons/<Name>.png` and `<Name>.colour` |
| Logos | `~/Library/Application Support/BraveProfiles/logos/<Name>.png` |
| Built icon tool | `~/Library/Application Support/BraveProfiles/icon-tool` |
| Router files and log | `~/Library/Application Support/BraveProfiles/router/` |
| Download work folder | `~/Library/Application Support/BraveProfiles/tmp.noindex/` |
| Old copies that could not be deleted | `~/Library/Application Support/BraveProfiles/previous.noindex/` |

Folder names end in `.noindex` so Spotlight skips them. That keeps the copies out of search results.

## Security model

The tool separates profiles into apps. It is not a security sandbox. A profile is not protected from the other profiles or from other programs on your Mac.

What the scripts do to limit harm.

- Nothing needs `sudo`. Every script refuses to run as root.
- Everything is created inside your home folder.
- Profile data, logs and status files are readable by you only.
- The regular Brave app and its profiles are only read.
- Every copy of Brave is checked against Brave's signing team when it is made.
- Brave is downloaded only from fixed addresses on Brave's own hosts, over HTTPS without redirects.
- A download that fails any check is never installed.
- The logo fetch uses HTTPS only, stays on the site you name and keeps only a PNG picture.
- Profile names are checked in every script, so a name cannot point at another folder.
- No text from the network reaches a shell. The scripts have no `eval`.
- The router accepts only `http`, `https` and `file` links, and starts only Brave apps from two fixed places.
- The router log holds only the scheme and the host of a link.

What this does not cover.

- The checks trust Apple's signing system and one fixed team id. A compromise of either defeats them.
- Brave's own updater also checks an Ed25519 signature from the feed. This tool does not.
- `codesign` runs without `--strict` on the Brave app, because Brave's own app does not pass it.
- The launcher checks the signature and the team id only. The full set of checks runs in the updater.
- A copy is checked when it is made, not at every start. The router does not check it either.
- App copies sit in your home folder. Any program running as you can change them between checks.
- Launchers, the router app and the background job file can be readable by other users of the Mac.
- A custom icon is set on the app copy after its signature check.
- The router is signed for your Mac only. It is not notarized.
- When the router starts Brave with a link, the full address is on Brave's command line. Other programs on your Mac can read that.
- Profile data is not encrypted by this tool. It holds logins and cookies.
- Parts of the tool have not been seen in real use. See [Project status](#project-status).

There is no security guarantee. See [Security](#security) in the disclaimer.

### Report a vulnerability

Report security problems in private. Do not open a public issue for a security problem.

Use the repository's private "Report a vulnerability" function. It is under the Security tab of https://github.com/natemate90/browser-profile-splitter.

Include the steps to reproduce and the version or commit you used. There is no promise of a reply or a fix within a set time.

## Privacy

Browser Profile Splitter collects nothing. It sends nothing to the author. It has no analytics, no telemetry and no crash reports.

These are the only network requests the tool itself makes.

| Request | Host | Made by |
| --- | --- | --- |
| Latest version number | `versions.brave.com` | `brave-profile-update.sh` |
| Update feed with the download address and size | `updates.bravesoftware.com` | `brave-profile-update.sh` |
| Disk image download | `updates-cdn.bravesoftware.com` | `brave-profile-update.sh` |
| A page, its web manifest and up to 8 icon files | The website you name, and its subdomains | `brave-profile-new.sh`, only when you give it a website address for the logo |

The installer, the launcher, the icon script, the removal scripts and the link router make no network requests.

Those hosts see what any web server sees, such as your IP address and the time. Their operators' own privacy policies apply.

Brave itself is a browser and makes its own requests. This tool does not change that.

Files the tool writes on your Mac.

- `launcher.log` and `update.log` hold times, version numbers, profile names and local paths.
- `router/router.log` holds one line per clicked link: the time, the scheme and host, and the profile.
- `router/last-used` holds the path of the Brave you used last.

Nothing in these files leaves your Mac through this tool.

## Troubleshooting

All paths are inside `~/Library/Application Support/BraveProfiles/`.

| File | What it holds |
| --- | --- |
| `launcher.log` | What each profile start did, and why an update of a copy failed. |
| `update.log` | One line per step of each updater run. A new file starts at 512 KB. |
| `update-status` | The time of the last check, the last success and the last error. |
| `update-agent.err` | Errors from macOS when the daily run cannot start. |
| `router/router.log` | One line per clicked link. A new file starts at 512 KB. |
| `router/last-click` | The line of the newest click only. |

A router log line looks like this.

```
2030-01-01 12:00:00 link=https://example.com copy="Brave Work" found=record way=1 outcome=sent-front-yes picked=timeout
```

Common messages.

| Message | What to do |
| --- | --- |
| `Stopped: do not run this with sudo.` | Run the script as yourself. |
| `Stopped: no Brave app passed its signature check. ...` | Run `./brave-profile-update.sh` to fetch Brave. |
| `Stopped: quit Brave first, so the profile is not copied while it is in use.` | Quit the regular Brave, then run the installer again. |
| `Stopped: "..." already exists. ...` | That profile is set up already. Remove it first with `brave-profile-remove.sh` to start over. |
| `Stopped: a profile named "..." already exists: ...` | Choose another name, or remove that profile first. |
| `Stopped: quit Brave <Name> first, so its app copy can be replaced.` | Quit that profile, then run the icon script again. |
| `Stopped: the Swift compiler is missing. ...` | Run `xcode-select --install`. |
| `Stopped: add --yes to run without questions. Nothing was changed.` | `brave-profile-new.sh` ran outside a terminal. Add `--yes`. |
| `Stopped: no profile named "..." was found.` | Check the spelling of the name. |
| `Stopped: see the list above. Nothing was changed.` | The uninstall found a reason to stop. Read the lines under "This stops the run:". |
| `Stopped: this updater only fetches Brave for Apple Silicon Macs.` | Intel Macs are not supported. |
| `Stopped: the home folder has an unexpected path` | The daily run needs a standard home folder. |
| `Failed: less than 3 GB is free on the disk. ...` | Free some space and run the updater again. |
| `Could not reach Brave: ...` | Check the network. The updater tries again at the next run. |
| `Another update run is in progress. Nothing was done.` | Wait. If it stays for over 2 hours, restart the Mac. |
| `Failed: the downloaded Brave was refused. Failed checks: ...` | Nothing was installed. Read `update.log` and report it. |
| Message box: "The Brave updater is missing" | Run `./brave-profile-update-install.sh` again. |
| Links open in the wrong profile | Read `router/last-click`. The `found` field says how the profile was chosen. |
| `outcome=dropped-not-http-https-or-file` | The router refused that kind of link. |
| `outcome=failed-no-brave-found` | No Brave was running and none was named. Create `router/default-copy`. |

The updater ends with code `0` on success, `1` on a failure and `2` on wrong usage or a refused start.

## Known limitations

- **Apple Silicon only.** The updater fetches the arm64 build of the stable channel. Nothing else.
- **Parts not seen in real use.** See [Project status](#project-status).
- **Copied profiles.** A profile copied from the regular Brave could not read the sync key. Start empty and join the sync chain.
- **`spctl` output.** The Gatekeeper check expects exact lines of text. They matched on macOS 26. Other versions have not been seen.
- **Late updates.** A profile updates only when it starts. One left open for weeks stays on an old Brave.
- **The copy without the launcher.** It opens your regular Brave data under the profile's name.
- **Dock.** "Keep in Dock" on a running profile pins the app copy, not the launcher. Add the launcher to the Dock instead.
- **Router skips the launcher.** A profile started by the router is not brought up to date first.
- **Nine numbers.** The switcher numbers nine profiles. A tenth is not listed, unless you used it last.
- **macOS prompts.** macOS may ask for permission when a copy is replaced. If you refuse, the old copy keeps working.
- **Leftover copies.** macOS may refuse to delete an old copy. The log names it in `previous.noindex`.
- **Disk space.** Each profile holds a full copy of Brave, about 500 MB.
- **`launcher.log` grows.** It is never trimmed. Delete it when it gets large.
- **Fixed names.** The message boxes, the router and the folders carry fixed names such as "Brave Link Router".
- **Brave only.** Other Chromium browsers may be supported later. Nothing is promised.

## FAQ

**Why not use Brave's own profile menu?**
It works, but all profiles share one app. Command-Tab, the Dock and window switchers cannot tell them apart.

**Does this change my regular Brave?**
No. The regular Brave app and its data are only read.

**Do I need the regular Brave at all?**
No. The updater can fetch Brave on its own. The router's last fallback does use the regular Brave, so create `router/default-copy` first.

**Where are my logins and history?**
In `~/Library/Application Support/BraveProfiles/data/<Name>/`. Back that folder up while the profile is closed.

**Does this keep my profiles safe from each other?**
No. It separates them into apps. It is not a security sandbox.

**Can I rename a profile?**
There is no rename script. Set up a new profile under the new name.

**Why does macOS say a background item was added?**
The daily update run is a LaunchAgent. macOS announces every new one.

**Why does the router ask to control Brave Browser?**
It hands the link to the running Brave directly. Without that permission it uses a slower way.

**Does it work with Brave Beta or Nightly?**
No. The addresses, the bundle id and the app name are fixed to the stable channel.

**Is this allowed by Brave's terms?**
That is for you to check. See [Your responsibility](#your-responsibility).

## Tests

```
./tests/test-update.sh
./tests/test-new.sh
./tests/test-uninstall.sh
```

| Script | What it covers |
| --- | --- |
| `tests/test-update.sh` | The updater and the launch script. |
| `tests/test-new.sh` | `brave-profile-new.sh`, with its questions and its logo fetch. |
| `tests/test-uninstall.sh` | `brave-profile-uninstall-all.sh` and `brave-profile-remove.sh`. |

The tests use no network and no real folder. Each one copies the scripts to a temp folder and points them at fake folders there.

They replace tools such as `codesign`, `spctl`, `curl`, `hdiutil`, `osascript`, `pgrep`, `launchctl` and `sleep` with fakes. `test-new.sh` also replaces the installer and the icon script with fakes.

`test-new.sh` needs `python3`, which comes with the Command Line Tools.

So the tests prove the logic of the scripts. They do not prove real downloads, real signature checks or real removals.

The installer, the icon script, the icon tool, the daily-run scripts and the link router have no tests of their own.

## Planned

- A single `psplit` command in place of the separate scripts. It does not exist yet.

## Contributing

Issues and pull requests are welcome at https://github.com/natemate90/browser-profile-splitter.

- Keep changes small and say what you tested, and on which macOS version.
- Run the three scripts in `tests/` before you open a pull request.
- Scripts keep their fixed `PATH`, `set -euo pipefail` and `umask 077`.
- No `sudo`, no `eval`, and no new network hosts without a clear reason.
- Do not add logos or other trademarks of third parties.
- Report security problems in private. See [Report a vulnerability](#report-a-vulnerability).

By contributing, you agree that your contribution is published under the project's licence. See [Licence](#licence).

The author may decline any change. There is no promise of a reply.

## Support the author

Browser Profile Splitter is made by `natemate90` in spare time. If it helps you, you can say thanks here.

https://buymeacoffee.com/natemate90

A donation is a gift. It buys no support, no features and no warranty.

## Licence

Browser Profile Splitter is released under the MIT licence. The full text is in the [LICENSE](../LICENSE) file in this repository.

Copyright (c) 2026 natemate90

The licence text and the [Disclaimer](#disclaimer) below apply together. Where they differ, the `LICENSE` file decides.

Brave is not part of this project and is not covered by this licence. Brave's own licences and terms apply to it.

## Disclaimer

This section is not legal advice. It states the terms on which this software is offered.

### No warranty

THE SOFTWARE IS PROVIDED "AS IS" AND "AS AVAILABLE", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED. THIS INCLUDES, WITHOUT LIMITATION, ANY WARRANTY OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE, TITLE, NON-INFRINGEMENT, SECURITY, ACCURACY, AND UNINTERRUPTED OR ERROR-FREE OPERATION.

No statement in this manual, in the README, in an issue, or anywhere else creates a warranty. The whole risk of using the software, and of its quality and results, is yours.

### Limitation of liability

TO THE FULLEST EXTENT PERMITTED BY APPLICABLE LAW, IN NO EVENT SHALL THE AUTHORS, COPYRIGHT HOLDERS OR CONTRIBUTORS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN CONTRACT, TORT (INCLUDING NEGLIGENCE) OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE, ITS USE, OR THE INABILITY TO USE IT.

THIS INCLUDES, WITHOUT LIMITATION, ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, CONSEQUENTIAL, EXEMPLARY OR PUNITIVE DAMAGES; LOSS OF DATA; LOSS OF PROFITS, REVENUE OR GOODWILL; BUSINESS INTERRUPTION; SECURITY INCIDENTS OR UNAUTHORISED ACCESS; AND DAMAGE TO SOFTWARE, ACCOUNTS OR DEVICES. IT APPLIES EVEN IF THE AUTHORS OR CONTRIBUTORS HAVE BEEN ADVISED OF THE POSSIBILITY OF SUCH DAMAGES.

Some jurisdictions do not allow the exclusion of certain warranties or the limitation of certain liabilities. In those jurisdictions, the exclusions and limitations above apply only to the extent the law permits. Nothing here excludes liability that cannot be excluded by law.

### Your responsibility

By using this software you accept that it does the following on your Mac.

- It copies and modifies application bundles.
- It downloads software from a third party and installs it in your home folder.
- It can take over the role of default browser.
- It installs a background job that runs every day and at login.
- It handles browser profile data, including logins, cookies and history.

You are responsible for the following.

- Keeping backups of your data, and testing that they restore.
- Reading and understanding the code before you run it.
- Deciding whether the software is suitable and safe for your purpose and your device.
- Complying with the licence and terms of the browser vendor and of any other third party.
- Complying with the rules of your employer or organisation on any device they manage.
- Any logo, name or other material you add.

The authors and contributors owe no support. They do not promise updates, bug fixes, security fixes or continued development. The project may change or end at any time without notice.

### Not affiliated

Browser Profile Splitter is an independent project. It is not affiliated with or endorsed by Brave Software, Inc. It is also not affiliated with, endorsed by, sponsored by or supported by Apple Inc., Google LLC or any other company.

The name "Brave" is used only to say which browser the tool works with.

Brave and the Brave logo are trademarks of their owner. macOS, Apple and other names and logos are trademarks of their respective owners. They are used here only to describe what the software works with.

This project ships no Brave logo and no other third-party logo. It ships no third-party software either. Brave is downloaded by you, from its vendor, to your own Mac.

The recoloured icon is produced on your own Mac, from your own copy of the browser. It is not distributed by this project.

Any logo you add is your responsibility. Make sure you have the right to use it.

### Security

No security guarantee is given. The tool separates profiles into apps. It is not a security sandbox.

The verification steps reduce risk. They cannot remove it.

The software may contain errors that weaken the security of your browser, your accounts or your Mac. Parts of it have not been seen in real use, as stated in [Project status](#project-status).

Report vulnerabilities in private. See [Report a vulnerability](#report-a-vulnerability).

### Privacy

The software collects nothing and sends nothing to the author. The requests it makes are listed under [Privacy](#privacy).

Third parties that receive those requests handle them under their own policies. The authors have no control over that.
