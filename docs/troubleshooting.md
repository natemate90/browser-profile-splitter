# Troubleshooting

Most messages say what to do. This page covers the rest.

## Where things are

Launchers and the link router are in `~/Applications`. Everything else is in `~/Library/Application Support/BraveProfiles/`.

| File or folder | What it holds |
| --- | --- |
| `data/<Name>/` | The profile's logins, history and bookmarks. Back it up while the profile is closed. |
| `apps.noindex/` | The app copy of each profile. |
| `master.noindex/` | The checked Brave that copies are made from. |
| `launcher.log` | What each profile start did. It is never trimmed, so delete it when it gets large. |
| `update.log` | One line per step of each updater run. |
| `update-status` | The time of the last check, the last success and the last error. |
| `router/last-click` | How the newest link was handled. `router/router.log` holds all of them. |

## Messages

| Message | What to do |
| --- | --- |
| `Stopped: no Brave app passed its signature check. ...` | Run `./brave-profile-update.sh` to fetch Brave. |
| `Stopped: "..." already exists. ...` | That profile is set up already. Remove it first with `brave-profile-remove.sh`. |
| `Stopped: see the list above. Nothing was changed.` | The uninstall found a reason to stop. Read the lines under "This stops the run:". |
| `Another update run is in progress. Nothing was done.` | Wait. If it stays for over 2 hours, restart the Mac. |
| `Failed: the downloaded Brave was refused. Failed checks: ...` | Nothing was installed. Read `update.log` and report it. |
| Message box: "The Brave updater is missing" | Run `psplit autoupdate on`. With the scripts, run `./brave-profile-update-install.sh` again. |
| Links open in the wrong profile | Read `router/last-click`. The `found` field says how the profile was chosen. |
| `outcome=failed-no-brave-found` | No Brave was running and none was named. Create `router/default-copy`. |

## Known limitations

- **Stable Brave on Apple Silicon only.** Beta, Nightly and Intel builds are not fetched.
- **`spctl` output.** The Gatekeeper check expects exact lines of text. They matched on macOS 26.
- **Late updates.** A profile updates only when it starts. One left open for weeks stays on an old Brave.
- **Router skips the launcher.** A profile started by the router is not brought up to date first.
- **Nine numbers.** The switcher numbers nine profiles. A tenth is not listed, unless you used it last.
- **Leftover copies.** macOS may refuse to delete an old copy. The log names it in `previous.noindex`.

## FAQ

**Do I need the regular Brave at all?**
No. The router's last fallback does use it, so create `router/default-copy`.

**Can I rename a profile?**
There is no rename script. Set up a new profile under the new name.

**Is this allowed by Brave's terms?**
That is for you to check. See [Your responsibility](disclaimer.md#your-responsibility).
