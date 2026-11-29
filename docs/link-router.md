# Link router and switcher

"Brave Link Router" is a small app without a window. Set it as your default browser. It then passes each clicked link to a Brave profile.

![The switcher panel with three profiles, number keys and a countdown bar](screenshots/switcher.png)

## Install

In [the app](app.md#links), open Links and turn on "Open links with Brave Link Router". Then click "Make Default…".

With `psplit`:

```
psplit router on
```

This puts the router in `~/Applications`. It compiles nothing. It takes the `LinkRouter` program next to `psplit` and signs the app ad hoc, for your Mac only.

1. Quit System Settings if it is open, then open it again.
2. Go to Desktop & Dock, then "Default web browser".
3. Choose "Brave Link Router" and confirm the dialog.
4. Click a link in another app.
5. macOS may ask once if the router may control Brave Browser. Allow it.

If you refuse in step 5, links still open, in a slower way. Change the answer under Privacy & Security, then Automation.

```
psplit router status
psplit router off
```

- Run `psplit router on` again to replace the router with a newer one. A running router is quit first.
- `psplit router status` says if the router is installed, running and the default browser. It says when the installed router differs from the `LinkRouter` next to `psplit`.
- `psplit router off` removes the app. It stops while the router is the default browser.
- `psplit router off` keeps the `router` folder. Your settings and the click log stay.

## Which profile gets the link

With a Brave running, the link goes to the Brave you brought to the front last.

With no Brave running, the router starts one in this order.

1. The profile you used last.
2. The profile named in `default-copy`.
3. The regular Brave in `/Applications`.

Only `http`, `https` and `file` links are accepted. Anything else is dropped and logged.

## The switcher

A small panel appears when a link is clicked and more than one Brave is running.

- It lists your profiles by name, also those that are not running. The first nine get a number.
- The Brave you used last has a coloured frame. It is the default.
- A bar runs out in five seconds. Then the link opens in the default.
- The countdown pauses while the pointer is over the panel.
- A "Buy me a coffee" link opens your link in the default, and the author's donation page next to it.

| Key | What happens |
| --- | --- |
| `1` to `9`, or a click on an entry | The link opens in that profile. It is started if it is not running. |
| Return, Enter or Space | The link opens in the default at once. |
| Escape | The link is not opened. |

## Settings

The Links pane of the app sets all three. They are small text files in `~/Library/Application Support/BraveProfiles/router/`. You can also write them by hand.

| File | What it holds |
| --- | --- |
| `default-copy` | One profile name, for example `Work`. |
| `order` | One profile name per line. These come first in the switcher, in this order. |
| `switcher-seconds` | One number from `0` to `5`, for example `1.5`. `0` switches the panel off. Anything else means `5`. |
