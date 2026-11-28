# Install: extras

The install steps are in the [README](../README.md#install). Read the scripts before you run them. They change files on your Mac.

## Requirements

- A Mac with Apple Silicon. The updater stops on Intel Macs.
- macOS 14 or later for the link router and the app.
- The Xcode Command Line Tools. The icon tool and the link router are built with `swiftc`.
- About 500 MB of disk space per profile, and 3 GB free for each update download.
- A standard home folder, directly inside the system's users folder.

You can skip the fetch if Brave is already in `/Applications`. The scripts then copy that one.

## Options of `brave-profile-new.sh`

```
./brave-profile-new.sh --name Work --colour "#3366CC" --yes
```

| Option | What it does |
| --- | --- |
| `--name <Name>` | The profile name. |
| `--colour <#hex>` | The icon colour. `--color` works too. |
| `--logo <path or address>` | A PNG file or a website address. See [Icons and logos](icons.md#a-logo-through-brave-profile-newsh). |
| `--label <text>` | The label on the icon. The default is the first 12 characters of the name. |
| `--yes` | Asks no question about the logo or the label, and skips the final `yes`. |

- Without options it asks for each value, lists what it will set up and waits for `yes`.
- It always makes an empty data folder. It stops if the profile already exists.
- At the colour question, Enter opens the colour window of macOS.
- If the icon cannot be made, the profile is still set up, with Brave's own icon.

A name may hold letters, digits, spaces and dashes, 31 characters at most. Quote a name with a space, for example `"Client A"`.

## The separate commands

`brave-profile-new.sh` runs these three for you. The installer never overwrites an existing profile.

```
./brave-profile-install.sh Work
./brave-profile-icon.sh Work "#3366CC" Work
open "$HOME/Applications/Brave Work.app"
```

## Copy an existing profile

**This has been seen to fail.** The copied profile could not read Brave's sync key. Use an empty profile and join your sync chain inside it.

The installer can still copy a profile of your regular Brave. Quit Brave first. The original is only read.

```
./brave-profile-install.sh Personal "Profile 1"
```

The second argument is the profile's folder name: `Default`, or a name like `Profile 1`.

## Daily use

- Start a profile with its launcher in `~/Applications`, for example `Brave Work.app`.
- Always use the launcher. The app copy started on its own opens your regular Brave data.
- A profile takes a new Brave version at its next start. Quit and reopen it to update.
- To keep a profile in the Dock, add the launcher, not the running app.
