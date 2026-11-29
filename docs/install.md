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

## The same with `psplit`

`psplit` is the Swift program that will replace the scripts. Both exist for now. `psplit profile` has only passed its tests.

```
psplit profile add Work --colour "#3366CC" --yes
psplit profile list
```

| Part | What it does |
| --- | --- |
| `<Name>` | The profile name. Leave it out and `psplit` asks for it. |
| `--colour <#hex>` | The icon colour. `--color` works too. |
| `--logo <path or address>` | A PNG file or a website address. See [Icons and logos](icons.md#the-same-with-psplit). |
| `--label <text>` | The label on the icon. The default is the first 12 characters of the name. |
| `--yes` | Asks no question about the logo or the label, and skips the final `yes`. |

- It asks for what you leave out, lists what it will set up and waits for `yes`.
- Without a terminal it needs the name, `--colour` and `--yes`.
- It always makes an empty data folder. It cannot copy an existing profile. See the next section for why.
- It stops if any part of the profile already exists. It never overwrites one.
- If a step fails, it removes what it had made. No half profile is left behind.
- It opens no colour window. Type the colour, or give it with `--colour`.
- The `Launcher` program must sit next to `psplit`. It becomes the program inside each launcher.

`psplit profile list` shows every profile with its Brave version. It says which one is running.

A launcher gets the same app id from `psplit` as from the scripts. A space is written as a dash in it, as in `local.brave-profile.Client-A`. So "Client A" and "Client-A" would get one id. `psplit` refuses the second of two such names and says why.

- A wrong option, name, colour or label stops `psplit` with exit status 2. It names the wrong word first.
- A logo that cannot be used stops it with exit status 1. Only a site that has no fitting icon lets it go on with the label.
- Questions are written to the error output. So they stay visible when the normal output is sent to a file.
- An option may be written as `--colour=#3366CC`. Put `--` before a name that starts with a dash.
- What `psplit` adds, changes and removes is written to `launcher.log` in the `BraveProfiles` folder.

### Use kept data again

`psplit profile remove Work` keeps the data folder of Work. This command builds the profile around that folder again.

```
psplit profile add Work --colour "#3366CC" --use-existing-data
```

- Nothing inside the data folder is changed. The list before the `yes` question says that existing data is used.
- The folder must be a real folder of yours, under exactly that name. The launcher and the app copy must not exist.
- Without `--use-existing-data`, `psplit profile add` stops when the data folder exists, and names this option.
- If a step fails, the data folder is left exactly as it was.

### Renew the launchers

`psplit profile renew` gives every launcher the `Launcher` program that sits next to `psplit`. Run it after you get a new `psplit`. `psplit autoupdate on` does the same as one of its steps.

## Copy an existing profile

**This has been seen to fail.** The copied profile could not read Brave's sync key. Use an empty profile and join your sync chain inside it.

The installer can still copy a profile of your regular Brave. Quit Brave first. The original is only read.

```
./brave-profile-install.sh Personal "Profile 1"
```

The second argument is the profile's folder name: `Default`, or a name like `Profile 1`.

`psplit` does not offer this copy.

## Daily use

- Start a profile with its launcher in `~/Applications`, for example `Brave Work.app`.
- Always use the launcher. The app copy started on its own opens your regular Brave data.
- A profile takes a new Brave version at its next start. Quit and reopen it to update.
- To keep a profile in the Dock, add the launcher, not the running app.
