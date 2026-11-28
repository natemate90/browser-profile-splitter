# Security and privacy

The tool separates profiles into apps. It is not a security sandbox. A profile is not protected from the other profiles or from other programs on your Mac.

There is no security guarantee. See [Security](disclaimer.md#security) in the disclaimer.

## What the scripts do to limit harm

- Nothing needs `sudo`. Everything is created inside your home folder.
- Profile data and logs are readable by you only.
- The regular Brave app and its profiles are only read.
- Brave comes only from fixed addresses on Brave's own hosts. See [What is checked](updates.md#what-is-checked).
- Every copy of Brave is checked against Brave's signing team when it is made.

## What this does not cover

- The checks trust Apple's signing system and one fixed team id. A compromise of either defeats them.
- Brave's own updater also checks an Ed25519 signature from the feed. This tool does not.
- `codesign` runs without `--strict` on the Brave app, because Brave's own app does not pass it.
- The launcher checks the signature and the team id only. The full set of checks runs in the updater.
- A copy is checked when it is made, not at every start. The router does not check it either.
- App copies sit in your home folder. Any program running as you can change them between checks.
- Launchers, the router app and the background job file can be readable by other users of the Mac.
- A custom icon is set on the app copy after its signature check.
- The router is signed for your Mac only. It is not notarized.
- When the router starts Brave with a link, the full address is on Brave's command line. Other programs can read that.
- Profile data is not encrypted by this tool. It holds logins and cookies.
- Parts of the tool have not been seen in real use. See [Project status](project-status.md).

## Report a vulnerability

Report security problems in private. Do not open a public issue for one.

Use "Report a vulnerability" under the Security tab of https://github.com/natemate90/browser-profile-splitter. Include the steps to reproduce and the commit you used.

## Privacy

Browser Profile Splitter collects nothing and sends nothing to the author. It has no analytics, no telemetry and no crash reports.

These are the only network requests the tool itself makes.

| Request | Host | Made by |
| --- | --- | --- |
| Latest version number | `versions.brave.com` | `brave-profile-update.sh` |
| Update feed | `updates.bravesoftware.com` | `brave-profile-update.sh` |
| Disk image download | `updates-cdn.bravesoftware.com` | `brave-profile-update.sh` |
| A page, its web manifest and up to 8 icons | The website you name, and its subdomains | `brave-profile-new.sh`, only for a logo from a website |

Those hosts see what any web server sees, such as your IP address and the time. Brave itself makes its own requests.

The logs stay on your Mac. The router log holds one line per clicked link: the time, the scheme, the host and the profile.
