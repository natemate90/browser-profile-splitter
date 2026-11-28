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
