# The app

"Browser Profile Splitter.app" is a small window with buttons for the scripts. The scripts work without it.

**Nobody has opened or clicked through the app yet.** It builds, and its parts were checked one by one.

## Build and open it

```
./app/build-dmg.sh
```

This writes `dist/Browser-Profile-Splitter.dmg`. The app has no Developer ID signature and is not notarized. So macOS may block it the first time.

1. Open the disk image and drag the app onto the Applications folder.
2. Open the app there. macOS says it could not check the app. Click "Done".
3. Open System Settings, then Privacy & Security, and scroll down to "Security".
4. Click "Open Anyway" next to the line about the blocked app, and again in the dialog.

The exact words differ between macOS versions. On macOS 14, hold Control, click the app and choose "Open".

Only allow the app if you trust where the disk image came from. Build it yourself if you are not sure.

## What it does

| Part of the window | What it does |
| --- | --- |
| The list and "Open" | Shows every profile and opens the chosen one. |
| "New profile…" | Asks for a name, a colour, a label and a PNG logo. Then it runs `brave-profile-new.sh`. |
| "Fetch or update Brave" | Runs `brave-profile-update.sh`. The output stays still for a few minutes. |
| "Install daily updates" | Runs `brave-profile-update-install.sh`. |
| "Install link router" | Runs `router/install.sh`. Then it tells you how to choose the default browser. |
| "Uninstall…" | Shows the Terminal command for the removal scripts. It removes nothing itself. |
| The output area | Shows what the running script prints, and how it ended. |

## What it does not do

- It removes nothing. The removal scripts need a terminal, and they leave the app itself in place.
- It cannot fetch a logo from a website, copy an existing profile or change an icon later.
- It does not set the default browser and does not update itself.

## How it runs the scripts

The app copies its scripts to a private temp folder before each run. It removes the download mark of macOS, called quarantine, from that copy only.

Without this, the installed updater and the launchers would carry the mark. macOS could then refuse to start them.
