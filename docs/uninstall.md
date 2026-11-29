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

## What "removed" means

- Most items are moved to the Trash under a name that starts with `BraveProfiles`.
- An item the Trash does not take is deleted for good.
- The daily run, the installed updater, its status files and the router app are deleted for good.

Deleted profile data cannot be brought back once the Trash is empty.

The regular Brave and its data are never touched.

## Remove single parts

`./router/uninstall.sh` removes only the link router and its `router` folder. Change the default browser first. This script does not check it.

`./brave-profile-update-uninstall.sh` removes only the daily run. The master and `update.log` stay.
