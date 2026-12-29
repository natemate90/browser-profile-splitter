# Install: extras

The install steps are in the [README](../README.md#install). Read the code before you run it. It changes files on your Mac.

## Requirements

- A Mac with Apple Silicon. The updater stops on Intel Macs.
- macOS 14 or later.
- Apple's command line tools, to build. Get them with `xcode-select --install`.
- About 500 MB of disk space per profile, and 3 GB free for each update download.
- Your own user account. Nothing runs as root.

You can skip the fetch if Brave is already in `/Applications`. A new profile then copies that one.

## Build it yourself

Run each step in Terminal.

1. Install Apple's command line tools. Skip this if you have them.

   ```
   xcode-select --install
   ```

2. Get the code.

   ```
   git clone https://github.com/natemate90/browser-profile-splitter
   cd browser-profile-splitter
   ```

3. Build the app. This puts a disk image in `dist/`.

   ```
   make dmg
   ```

4. Or build only the command line programs. They land in `.build/release/`.

   ```
   make build
   ```

## Where `psplit` is

`psplit` is the command line program. The pages here write only `psplit`. Type its full path.

| After | Path |
| --- | --- |
| `make build` | `.build/release/psplit` |
| `psplit autoupdate on` | `~/Library/Application Support/BraveProfiles/bin/psplit` |

The `Launcher` and `LinkRouter` programs must sit next to `psplit`. Both builds put them there.

`psplit --help` lists every command.

## Add a profile

In [the app](app.md#profiles), click "New Profile…". With `psplit`:

```
psplit profile add Work --colour "#3366CC" --yes
psplit profile list
```

| Part | What it does |
| --- | --- |
| `<Name>` | The profile name. Leave it out and `psplit` asks for it. |
| `--browser brave` or `--browser chrome` | The browser. Without it, `psplit` asks at a terminal when Chrome can be used, and takes Brave otherwise. |
| `--colour <#hex>` | The icon colour. `--color` works too. |
| `--logo <path or address>` | A PNG or SVG file, or a website address. See [Icons and logos](icons.md#a-logo-from-a-website). |
| `--label <text>` | The label on the icon. The default is the first 12 characters of the name. |
| `--yes` | Asks no question about the logo or the label, and skips the final `yes`. |

- It asks for what you leave out, lists what it will set up and waits for `yes`.
- Without a terminal it needs the name, `--colour` and `--yes`.
- It always makes an empty data folder.
- It stops if any part of the profile already exists. It never overwrites one.
- If a step fails, it removes what it had made. No half profile is left behind.
- If only the icon cannot be made, the profile is still set up, with Brave's own icon.

A name may hold letters, digits, spaces and dashes, 31 characters at most. Quote a name with a space, for example `"Client A"`.

A space is written as a dash in the app id, as in `local.brave-profile.Client-A`. So "Client A" and "Client-A" would get one id. The second of two such names is refused.

`psplit profile list` shows every profile with its browser and version. It says which one is running.

`--browser chrome` copies the Google Chrome in `/Applications`. See [Chrome profiles](app.md#chrome-profiles).

- A wrong option, name, colour or label stops `psplit` with exit status 2. It names the wrong word first.
- A logo that cannot be used stops it with exit status 1. Only a site that has no fitting icon lets it go on with the label.
- An option may be written as `--colour=#3366CC`. Put `--` before a name that starts with a dash.
- What `psplit` adds, changes and removes is written to `launcher.log` in the `BraveProfiles` folder.

## Use kept data again

Removing a profile keeps its data folder. You can build the profile around that folder again.

In the app, "New Profile…" offers "Use the data that is still there". With `psplit`:

```
psplit profile add Work --colour "#3366CC" --use-existing-data
```

- Nothing inside the data folder is changed. The list before the `yes` question says that existing data is used.
- The folder must be a real folder of yours, under exactly that name. The launcher and the app copy must not exist.
- Without `--use-existing-data`, `psplit profile add` stops when the data folder exists, and names this option.
- If a step fails, the data folder is left exactly as it was.

## Copy an existing profile

This is not offered. A profile copied from an existing Brave profile folder was seen to lose Brave's sync key.

Use an empty profile and join your sync chain inside it.

## Daily use

- Start a profile with its launcher in `~/Applications`, for example `Brave Work.app` or `Chrome Work.app`.
- Always use the launcher. The app copy started on its own opens your regular Brave data.
- A profile takes a new Brave or Chrome version at its next start. Quit and reopen it to update.
- To keep a profile in the Dock, add the launcher, not the running app. The app warns when the Dock holds the running app, and "Repair" swaps it. See [Profiles](app.md#profiles).

## Upgrade from the older scripts

An earlier version of this tool was a set of shell scripts. Their setup is taken over as it is.

- Profiles, data, icons and settings stay where they are.
- In the app, click "Finish Update". With `psplit`, run `psplit autoupdate on`.
- Each launcher then gets the `Launcher` program in place of the old launch script.
- A daily check that was on is then run by `psplit`. The old updater script in the `BraveProfiles` folder is removed.
- The button in the app also replaces an older link router. With `psplit`, run `psplit router on` for that.
