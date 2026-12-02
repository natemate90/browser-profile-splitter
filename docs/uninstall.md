# Uninstall

Every removal lists what it will do first. Nothing changes before you confirm.

Removing through the app's sheets has not been seen on a real Mac yet. See [Project status](project-status.md). Make a backup of any profile data you need first.

## Remove one profile

Quit the profile first.

In [the app](app.md#removing-and-profile-data), select the profile and click "Remove…". With `psplit`:

```
psplit profile remove Work
```

This removes the launcher, the app copies, the icon, the stored colour and the logo of that profile.

The data folder is kept. It holds the logins, history and bookmarks.

- `--dry-run` shows the list only.
- `--yes` skips the question that needs a typed `yes`. The data folder is still kept.
- `--delete-data` also removes the data folder. You must type `delete` at a terminal for that.
- `--yes` never answers the `delete` question. Without a terminal, `--delete-data` changes nothing.
- A profile opened while the question waits is left alone. It is checked again at the moment of removal.

Kept data can be used again. See [Use kept data again](install.md#use-kept-data-again).

## Remove everything

1. Quit every profile.
2. Open System Settings, then Desktop & Dock. Set "Default web browser" to another browser.
3. In [the app](app.md#advanced-uninstall), open Advanced and click "Uninstall Everything…". With `psplit`:

   ```
   psplit uninstall
   ```

It stops while a profile or an update runs, and while the router is the default browser. A running router does not stop it. It quits the router itself.

It removes these things.

- The daily check, the installed programs in `bin`, the status files and the temp folder.
- The link router app.
- Every launcher of a profile.
- The app copies, the master, the icons, the logos and the logs.
- What the older shell scripts left: their updater script and their built icon tool.

Profile data is kept unless you add `--delete-data`, or turn on "Also delete the profile data and the link settings" in the app.

The `router` folder, with your link settings and the click log, is kept together with the profile data. It goes when the data goes. The list names it under "Kept".

- `--dry-run`, `--yes` and `--delete-data` work as for `psplit profile remove`.
- `psplit` asks macOS for the default browser. If macOS gives no answer, you must type `yes` at a terminal to say another browser is the default.
- It leaves alone what it does not know, and lists it.
- The app itself stays. Drag it to the Trash afterwards.

## What "removed" means

- Most items are moved to the Trash of macOS. An item keeps its own name there, for example `Brave Work.app`, `Chrome Work.app` or `Work`.
- `psplit` prints where each item went. "Put Back" in Finder works for it.
- An item the Trash does not take is deleted for good.
- The daily check, its installed programs, its status files and the router app are deleted for good.

Deleted profile data cannot be brought back once the Trash is empty.

The regular Brave and Chrome and their data are never touched. Google's updater keeps updating the Chrome in `/Applications`.

## Remove single parts

- The link router: turn off "Install Brave Link Router" in the app, or run `psplit router off`. The `router` folder with your settings stays.
- The daily check: turn off "Check for a new Brave every day" in the app, or run `psplit autoupdate off`. The master and `update.log` stay.

See [Link router and switcher](link-router.md#install) and [The daily check](updates.md#the-daily-check).
