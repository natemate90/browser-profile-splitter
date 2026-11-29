# Uninstall

Both scripts list what they will do, then ask you to type `yes`. Nothing changes before that. Add `--dry-run` to see the list only.

Both have only passed their tests so far. See [Project status](project-status.md). Make a backup of any profile data you need first.

## Remove one profile

Quit the profile first.

```
./brave-profile-remove.sh Work
```

This removes the launcher, the app copies, the icon, the stored colour and the logo of that profile.

The data folder is kept. It holds the logins, history and bookmarks. Add `--delete-data` to remove it too. The script then asks you to type `delete`.

### The same with `psplit`

`psplit` is the Swift program that will replace the scripts. Both exist for now. `psplit profile remove` has only passed its tests.

```
psplit profile remove Work
```

- It removes the same things as the script, in the same way.
- `--dry-run` shows the list only.
- `--yes` skips the question that needs a typed `yes`. The data folder is still kept.
- `--delete-data` also removes the data folder. You must type `delete` at a terminal for that.
- `--yes` never answers the `delete` question. Without a terminal, `--delete-data` changes nothing.
- It checks again that the profile is not running at the moment it removes. A profile opened while the question waits is left alone.

`psplit` gives a launcher the same app id as the scripts do. So the scripts can remove a profile that `psplit` made, and `psplit` one that the scripts made.

## Remove everything

1. Quit every profile.
2. Open System Settings, then Desktop & Dock. Set "Default web browser" to another browser.
3. Run the script.

   ```
   ./brave-profile-uninstall-all.sh
   ```

The script stops while a profile, an update or the router runs. It also stops while the router is the default browser.

It removes these things.

- The daily update run, the installed updater, its status files and its temp folder.
- The link router and its `router` folder, with your configuration files.
- Every launcher made by the installer.
- The app copies, the master, the icons, the logos, the built icon tool and the logs.

Profile data is kept unless you add `--delete-data`.

### The same with `psplit`

`psplit uninstall` has only passed its tests.

```
psplit uninstall
```

- It stops while a profile or an update runs, and while the router is the default browser.
- A running router does not stop it. It quits the router itself.
- It removes the same things as the script. It also removes what `psplit` made: the `bin` folder and the launchers of `psplit profile add`.
- Its list names every file and folder that is deleted for good.
- `--dry-run`, `--yes` and `--delete-data` work as for `psplit profile remove`. `--yes` never answers the `delete` question.
- It asks macOS for the default browser. If macOS gives no answer, you must type `yes` at a terminal to say another browser is the default.
- It leaves alone what it does not know, and lists it.

Kept data can be used again. See [Use kept data again](install.md#use-kept-data-again).

## What "removed" means

- Most items are moved to the Trash. The scripts give them a name that starts with `BraveProfiles`.
- `psplit` uses the Trash of macOS. An item keeps its own name there, for example `Brave Work.app` or `Work`. `psplit` prints where each item went. "Put Back" in Finder works for it.
- An item the Trash does not take is deleted for good.
- The daily run, the installed updater, its status files and the router app are deleted for good.

Deleted profile data cannot be brought back once the Trash is empty.

The regular Brave and its data are never touched.

## Remove single parts

`./router/uninstall.sh` removes only the link router and its `router` folder. Change the default browser first. This script does not check it.

`./brave-profile-update-uninstall.sh` removes only the daily run. The master and `update.log` stay.

`psplit router off` removes only the link router app. It stops while the router is the default browser. It keeps the `router` folder with your configuration files. Only `psplit uninstall` removes that folder.

`psplit autoupdate off` removes only the daily run. See [Updates](updates.md#the-same-with-psplit).
