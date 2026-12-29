# Icons and logos

Each profile has a recoloured icon with a label or a logo on it.

In [the app](app.md#profiles), select the profile and click "Change Icon…". With `psplit`:

```
psplit profile icon <Name> [--colour <#hex>] [--label <text>] [--logo <path or address>]
```

- The profile must exist and must not be running.
- The colour is six hex digits, for example `"#3366CC"`. The app uses the colour window of macOS.
- Without `--colour`, the colour stored for the profile is used again.
- The label holds letters, digits, spaces and dashes, 12 characters at most.
- Without `--label`, the label stored for the profile is used again. With none stored, the first 12 characters of the name are used.
- A logo that cannot be used stops the change. Nothing is changed then.

The app copy is replaced with a fresh one that carries the new icon. The profile data is not touched.

## A logo from a PNG or SVG file

Choose "Choose PNG or SVG File…" in the app, or give the file to `--logo`.

- The file must be a PNG or an SVG of 20 MB at most. Each side of a PNG may be 4096 pixels at most.
- An SVG is drawn by macOS as a PNG with a longest side of 1024 pixels. Pictures it links to are not loaded.
- The logo is drawn on the icon, and the label is left out.
- It is stored at the path below.

```
~/Library/Application Support/BraveProfiles/logos/<Name>.png
```

To go back to the label, delete that PNG and change the icon again.

`psplit profile icon --logo` replaces a logo that is already there. `psplit profile add --logo` is refused when one is there. That logo is used.

## A logo from a website

Type the site in the app and click "Find Logo", or give the address to `--logo`.

```
psplit profile icon Work --logo example.com
```

- Only `https` is used. The search stays on the site you name and its subdomains.
- It reads the page, its icon links and its web manifest.
- It downloads at most 8 icons and keeps the largest square PNG of at least 128 pixels.
- A redirect is followed at most 3 times, and only inside the site you name.
- The page may be 5 MB, the web manifest 256 KB and each icon 3 MB at most.
- Every picture is written again as a PNG before it is stored.
- If none is found for a new profile, the profile gets the label instead.

## Whose logo

This project ships no logos. A company's logo belongs to that company. Check that you may use it. See [Not affiliated](disclaimer.md#not-affiliated).
