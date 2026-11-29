# Icons and logos

```
./brave-profile-icon.sh <Name> [#colour] [label]
```

- The profile must exist and must not be running.
- The colour is six hex digits, for example `"#3366CC"`. Without one, the colour window of macOS opens.
- The label holds letters, digits, spaces and dashes, 12 characters at most.
- Without a label, the profile name is used. A name over 12 characters then needs a label.

The script replaces the app copy with a fresh one that carries the new icon. The profile data is not touched.

## A logo of your own

Put a PNG at this path. Each side may be 4096 pixels at most.

```
~/Library/Application Support/BraveProfiles/logos/<Name>.png
```

Then run `brave-profile-icon.sh` again. The logo is drawn at the bottom right, and the label is left out.

To go back to the label, delete the PNG and run the script again.

This project ships no logos. A company's logo belongs to that company. Check that you may use it. See [Not affiliated](disclaimer.md#not-affiliated).

## A logo through `brave-profile-new.sh`

The `--logo` option and the logo question take a PNG file or a website address.

```
./brave-profile-new.sh --name Work --colour "#3366CC" --logo example.com
```

A file must be a PNG of 20 MB at most. A website address is handled like this.

- Only `https` is used. The script stays on the site you name and its subdomains.
- It reads the page, its icon links and its web manifest.
- It downloads at most 8 icons and keeps the largest square PNG of at least 128 pixels.
- If none is found, the profile gets the label instead.

`--logo` is refused when a logo is already at the path above. That logo is used.

## The same with `psplit`

`psplit` is the Swift program that will replace the scripts. Both exist for now. `psplit profile` has only passed its tests.

```
psplit profile icon <Name> [--colour <#hex>] [--label <text>] [--logo <path or address>]
```

- The profile must exist and must not be running.
- Without `--colour`, the colour stored for the profile is used again. No colour window opens.
- Without `--label`, the label stored for the profile is used again. It is kept in `icons/<Name>.label`. With none stored, the first 12 characters of the name are used.
- `--logo` takes a PNG file or a website address, as `psplit profile add` does. It stores the logo at the path above.
- `psplit profile icon --logo` replaces a logo that is already there. `psplit profile add --logo` is refused when one is there.
- A logo that cannot be used stops the command. Nothing is changed then.

It also replaces the program inside the launcher with the Swift `Launcher`. A profile made by the scripts has the bash launch script there until then. The launcher keeps its name, its app id and its place in the Dock.

The rules for a logo are the same as in the script. These limits hold in both.

- A redirect is followed at most 3 times, and only inside the site you name.
- The page may be 5 MB, the web manifest 256 KB and each icon 3 MB at most.
- Every picture is written again as a PNG before it is stored.

`psplit` refuses a logo with a side over 4096 pixels at once. The script only fails on it when it draws the icon.

`psplit` draws the icon and builds the icon file itself. It needs no built icon tool.
