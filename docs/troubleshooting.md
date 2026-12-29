# Troubleshooting

Most messages say what to do. This page covers the rest.

## Where things are

Launchers and the link router are in `~/Applications`. Everything else is in `~/Library/Application Support/BraveProfiles/`.

| File or folder | What it holds |
| --- | --- |
| `data/<Name>/` | The profile's logins, history and bookmarks. Back it up while the profile is closed. |
| `apps.noindex/` | The app copy of each profile. |
| `master.noindex/` | The checked Brave that copies are made from. |
| `bin/` | The programs of the daily check: `psplit`, `Launcher` and `LinkRouter`. |
| `launcher.log` | What each profile start did, and what was added, changed and removed. |
| `update.log` | One line per step of each updater run. |
| `update-status` | The time of the last check, the last success and the last error. |
| `router/last-click` | How the newest link was handled. `router/router.log` holds all of them. |

## Messages

| Message | What to do |
| --- | --- |
| `Stopped: no Brave app passed its signature check. ...` | Fetch Brave: "Update Now" in the app, or `psplit update`. |
| `Stopped: no Chrome app passed its signature check. ...` | Install Google Chrome in `/Applications`, from Google. |
| `Google's updater was left as it is: ...` in a log | Chrome or Google's `ksadmin` is missing or not signed by Google. Open the regular Chrome once, so that Google's updater installs itself. |
| "Chrome" is missing from "New Profile…" | Google Chrome is not in `/Applications`, or it is not signed by Google. |
| `Stopped: a profile named "..." already exists: ...` | That profile is set up already. Remove it first, or choose another name. |
| `Stopped: see the list above. Nothing was changed.` | The removal found a reason to stop. Read the lines under "This stops the run:". |
| `Another update run is in progress. Nothing was done.` | Wait. If it stays for hours, restart the Mac. |
| `Failed: the downloaded Brave was refused. Failed checks: ...` | Nothing was installed. Read `update.log` and report it. |
| Message box: "The daily check for a new Brave is off" | Turn the daily check on, in the app or with `psplit autoupdate on`. |
| "Brave was started from its app copy without the launcher." in the Profiles list | Click "Repair" on the row. It quits that Brave, which does not use the profile's data. Then open the profile from the app or from its launcher. |
| "The Dock icon opens the app copy, not the launcher." in the Profiles list | Select the profile and click "Repair". Or drag the icon out of the Dock and add the launcher from `~/Applications`. |
| macOS says that a new profile's app "is damaged and can't be opened" | Versions 0.2.9 to 0.3.11 made launchers that macOS refuses. Click "Cancel". Update the app, then click "Finish Update" if a bar offers it. If the launcher is in the Trash already, remove the profile and add it again. |
| Links open in the wrong profile | Read `router/last-click`. The `found` field says how the profile was chosen. The `rule` field says if a [rule](link-router.md#rules) was used. |
| `outcome=failed-no-brave-found` | No Brave was running and none was named. Choose a profile to start in the Links pane of the app. |

## Known limitations

- **Stable Brave on Apple Silicon only.** Beta, Nightly and Intel builds are not fetched.
- **`spctl` output.** The Gatekeeper check expects exact lines of text. They matched on macOS 26.
- **Late updates.** A profile updates only when it starts. One left open for weeks stays on an old Brave.
- **Router skips the launcher.** A profile started by the router is not brought up to date first.
- **Nine numbers.** The switcher numbers nine profiles. A tenth is not listed, unless you used it last.
- **Leftover copies.** macOS may refuse to delete an old copy. The log names it in `previous.noindex`.
- **No link rules for Chrome.** The link router and the switcher only know Brave profiles.
- **Brave started by macOS.** macOS may start a profile's app copy for something else, such as a Brave web app. That process is not the profile. The profile still opens, but its copy is not updated and it cannot be removed until that process has quit. "Quit and Reopen" for a new icon quits that process too. See [How a running profile is found](link-router.md#how-a-running-profile-is-found).
- **Kept data and the browser.** "Use the data that is still there" does not know which browser made that data. Choose the same browser as before. A profile with only its data left is listed by its name alone.

## FAQ

**Do I need the regular Brave at all?**
No. The router's last fallback does use it, so choose a profile to start in the Links pane.

**Can I rename a profile?**
There is no rename. Set up a new profile under the new name.

**Is this allowed by Brave's terms?**
That is for you to check. See [Your responsibility](disclaimer.md#your-responsibility).
