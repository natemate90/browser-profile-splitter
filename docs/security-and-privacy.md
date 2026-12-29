# Security and privacy

The tool separates profiles into apps. It is not a security sandbox. A profile is not protected from the other profiles or from other programs on your Mac.

There is no security guarantee. See [Security](disclaimer.md#security) in the disclaimer.

## What the programs do to limit harm

- Nothing needs `sudo`. Everything is created inside your home folder. The programs refuse to run as root.
- No program runs a shell. System tools are called by a fixed full path with a list of arguments.
- Profile data and logs are readable by you only.
- The regular Brave app and its profiles are only read. So is the Google Chrome in `/Applications`.
- Google's updater is told which Chrome to update. Only Google's own `ksadmin` is run for that, after its signature check. See [Updates of Chrome](updates.md#updates-of-chrome).
- Brave comes only from fixed addresses on Brave's own hosts. See [What is checked](updates.md#what-is-checked).
- Signatures are checked through Apple's Security framework. The requirement is tied to Apple's certificate chain and Brave's team id.
- Every copy of Brave is checked against that requirement when it is made. Nothing that fails is installed or swapped in.
- Every copy of Chrome is checked the same way, against Google's team id `EQHXZ8M8AV` and the bundle id `com.google.Chrome`. Nothing inside the copy is changed or signed again.
- The app installs a new version of itself only when the feed and the disk image are signed with the project's EdDSA key, and only after you click "Install Update". See [Updates of this app](updates.md#updates-of-this-app).
- Deleting profile data needs the typed word `delete`. No option answers that for you.
- A removal lists every item first. An item that changed since the list was made is left alone.

## What this does not cover

- The checks trust Apple's signing system and one fixed team id. A compromise of either defeats them.
- Brave's own updater also checks an Ed25519 signature from the feed. This tool does not.
- The Brave app is not checked in the strict mode, because Brave's own app does not pass it. The disk image is.
- Notarization and Gatekeeper are checked by the updater only. A copy for a profile is checked for the signature, the team id and the bundle id.
- A copy is checked when it is made, not at every start. The router does not check it either.
- App copies sit in your home folder. Any program running as you can change them between checks.
- Launchers, the router app and the background job file can be readable by other users of the Mac.
- A custom icon is set on the app copy after its signature check. A lost icon is set on a fresh copy of the app copy. That fresh copy passes the same signature check before it takes the old one's place.
- All Chrome copies share one "Chrome Safe Storage" item in the keychain, with the regular Chrome. Their data stays in separate folders.
- Before it points Google's updater back, the tool only reads the name and the team in the signature of the Chrome in `/Applications`. It does not check every file of it then.
- From version 0.2.9, the released app and its programs are signed with a Developer ID and notarized by Apple. For a short time after each merge, the release holds an ad hoc disk image until the notarized one replaces it. That release is not marked "latest" until then, so Sparkle never offers the ad hoc image.
- Whoever holds the project's private Sparkle key can sign an update that the app accepts. The key stays in the maintainer's keychain, with one offline copy. If it is lost, users update by hand once, to a version with a new key.
- Sparkle is third-party code inside the app. A security fix in Sparkle reaches the app only when the project raises its pinned version.
- The router and the launchers are signed ad hoc on your Mac, and so is an app you build yourself. That names no developer, so macOS cannot say who made them.
- When the router starts Brave with a link, the full address is on Brave's command line. Other programs can read that.
- A wrong rule can open a private link in the wrong profile. Whole host names and whole path parts are compared, so a lookalike such as `evilgithub.com` does not match `github.com`.
- A link that matches no rule can still open in any profile. So can a link with a path that cannot be worked out safely, when a rule with a path stops the search. No lower rule takes it.
- An imported CSV file can hold rules you did not choose. They are added below your own rules. Only import a file you trust, and read the list afterwards.
- In an export, no cell starts with `=`, `+`, `-` or `@`, which can start a formula. Sites and profile names always start with a letter or a digit. A site with a comma or a semicolon gets quotes, so a spreadsheet that separates cells at either one does not split it. A file that a spreadsheet saved again can lose those quotes. Names are not changed for this. A CSV file from someone else can hold formulas, so do not open one you do not trust in a spreadsheet.
- A site can redirect a link after it opened. Rules only see the link you clicked.
- Profile data is not encrypted by this tool. It holds logins and cookies.
- Parts of the tool have not been seen in real use. See [Project status](project-status.md).

## Report a vulnerability

Report security problems in private. Do not open a public issue for one.

Use "Report a vulnerability" under the Security tab of https://github.com/natemate90/browser-profile-splitter. Include the steps to reproduce and the commit you used.

## Privacy

Browser Profile Splitter collects nothing and sends nothing to the author. It has no analytics, no telemetry and no crash reports.

These are the only network requests the tool itself makes.

| Request | Host | Made when |
| --- | --- | --- |
| Latest version number | `versions.brave.com` | An update or a check runs. |
| Update feed | `updates.bravesoftware.com` | An update or a check runs. |
| Disk image download | `updates-cdn.bravesoftware.com` | An update finds a newer Brave. |
| Update feed of this app | `github.com`, which sends it from `release-assets.githubusercontent.com` | Once a day while "Check for a new version of this app every day" is on. It is on at first. Also when you click "Check Now" under "This app" or "Check for Updates…". |
| New version of this app | `github.com`, which sends it from `release-assets.githubusercontent.com` | You click "Install Update" in Sparkle's window. |
| A page, its web manifest and up to 8 icons | The website you name, and its subdomains | You ask for a logo from a website. |

Those hosts see what any web server sees, such as your IP address and the time. Brave itself makes its own requests.

The check for a new version of this app reads Sparkle's feed at `https://github.com/natemate90/browser-profile-splitter/releases/latest/download/appcast.xml`. Sparkle sends no details about your Mac, because its system profile is off. The app downloads and installs a new version of itself only after you click "Install Update".

The "Buy me a coffee" link in the switcher opens the author's donation page in your browser. Only a click on it does that.

The app and `psplit` read the Dock's list of kept apps whenever they list the profiles. The Profiles list does that every three seconds while it shows. They only look for an icon that opens a profile's app copy.

The app writes the Dock's settings only when you click "Repair" for a profile whose app copy has a Dock icon. It changes that one icon, writes its old and new address to `launcher.log`, and restarts the Dock. Apple does not document the format of these settings. The change was tried on a test Mac with macOS 26.

The switcher writes to the clipboard only when you copy a link in it. See [Copy a link](link-router.md#copy-a-link). It never reads the clipboard.

The logs stay on your Mac. The router log holds one line per clicked link: the time, the scheme, the host, the profile and how it was handled. It says if a rule was used. It never holds the site or the path of a rule.

The rules stay on your Mac, in the `rules` file. It names the sites you chose. The app writes it so that only your user can read it. An exported CSV file names the same sites and profiles. Only your user can read it at first, but a copy or a file saved by a spreadsheet can have other permissions.
