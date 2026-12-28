# Link router and switcher

"Brave Link Router" is a small app without a window. Set it as your default browser. It then passes each clicked link to a Brave profile.

![The switcher panel with three profiles, number keys, a "Copy Link" button and a countdown bar](screenshots/switcher.png)

## Install

In [the app](app.md#links), open Links and turn on "Install Brave Link Router". Then click "Make Default…".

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

A matching [rule](#rules) decides first. Without one, the router works like this.

With a Brave running, the link goes to the Brave you brought to the front last.

With no Brave running, the router starts one in this order.

1. The profile you used last.
2. The profile named in `default-copy`.
3. The regular Brave in `/Applications`.

Only `http`, `https` and `file` links are accepted. Anything else is dropped and logged.

### How a running profile is found

A process counts as a running profile only when two things match.

- It runs from the profile's app copy.
- Its `--user-data-dir` is the profile's own data folder.

The router and the launcher both check this. The regular Brave in `/Applications` is found by its place alone.

macOS sometimes starts a profile's app copy by itself, for example for a Brave web app. Such a process uses another data folder, so it is not that profile. A link for the profile then starts the profile next to it.

While such a process runs, the launcher does not bring a running profile forward through macOS. That could reach the other process. It starts the profile again instead. Brave hands that start to the running profile, which comes forward with a window.

## The switcher

A small panel appears when a link is clicked and more than one Brave is running. A [rule](#rules) can skip it, or show it with only some profiles.

- It lists your profiles by name, also those that are not running. The first nine get a number.
- The Brave you used last has a coloured frame. It is the default.
- A bar runs out in five seconds. Then the link opens in the default.
- The countdown stops for good when the pointer moves onto the panel. The panel then waits for your choice.
- An "Always open …" checkbox makes a rule. See [Always open a site in one profile](#always-open-a-site-in-one-profile).
- A "Copy Link" button copies the link and opens nothing.
- A "Buy me a coffee" link opens your link in the default, and the author's donation page next to it.

| Key | What happens |
| --- | --- |
| `1` to `9`, or a click on an entry | The link opens in that profile. It is started if it is not running. |
| Return, Enter or Space | The link opens in the default at once. |
| `C`, Command-C, or a click on "Copy Link" | The link goes on the clipboard. It is not opened. |
| `A` | Ticks the next "Always open …" checkbox. After the last one, none is ticked. |
| Escape | The link is not opened. |

Escape works while the panel is open, also when another app has the keyboard. That app does not get the key press. The router asks macOS for only that key, and gives it back when the panel closes. The other keys work only while the panel has the keyboard.

### Always open a site in one profile

Tick "Always open …" and pick a profile. The link opens there, and the site gets a [rule](#rules) with that profile. The next link to that site skips the switcher.

- The checkbox names the exact site of the rule. For most links that is the whole host, without `www.`.
- On `github.com`, `gitlab.com`, `bitbucket.org` and `linear.app`, the first part of the path names an organisation or a user. There you get two checkboxes: one with that part, and one for the whole site.
- When a rule with several profiles showed the switcher, you can only choose the site of that rule or a narrower one.
- A new rule comes last in the list, so it hides no other rule. A narrower one comes right above the rule that showed the switcher. It replaces an earlier rule for the same site.
- Ticking a checkbox stops the countdown.
- The regular Brave is dimmed while a checkbox is ticked, because a rule can only name a profile.
- With several links in one switcher, the checkboxes are about the first link.
- There is no checkbox for a link that no rule can match, such as a file or `localhost`.
- If the rule cannot be stored, the panel says so and stays open. Pick a profile again to open the link without a rule.

Change or remove the rule in the app, under Links.

### Copy a link

After a copy, the panel shows a tick and "Link copied". Then it closes, and the app you were in gets the keyboard back. Keys and clicks do nothing while the tick shows.

- The clipboard holds the whole link, as text. It replaces what was on the clipboard.
- With several links in that switcher, each one is on its own line.
- No profile is started and no link is opened.
- The log keeps only the scheme and the host of each link, with `outcome=copied`.
- If macOS refuses the clipboard write, the panel stays open and shows no tick.
- With "Reduce motion" on in System Settings, the tick and the text appear at once.
- The `C` key is found by its place on the keyboard. On a layout that moves the letters, such as Dvorak, it is the key that types C on a US keyboard.

## Rules

A rule opens the links to one site in the profiles you choose. Add rules in the app, under Links. See [Change the rules](app.md#change-the-rules).

| Profiles in the rule | What happens |
| --- | --- |
| One | The link opens there without the switcher. The profile is started if needed. |
| Several | The switcher shows only those, in the order of the rule, even when none of them is running. |

- The rules are read from top to bottom. The first match wins.
- With several profiles, the default is the one of them you used last. If that is not known, it is the first one.
- With the switcher off, the link opens in that default at once.
- The limit of nine choices holds here too. When there are more, the default is always one of the nine.
- A profile without its app copy or its data is left out. A rule without any profile left is skipped, and the rules below it are tried.
- When no rule applies, everything works as without rules.

### What a site matches

A site is a host with an optional path, for example `example.com` or `github.com/acme-org`.

- Only `http` and `https` links are checked. A port in the link is ignored.
- The host matches itself and its subdomains. `example.com` matches `chat.example.com`, but not `evilexample.com`.
- Capital letters and one dot at the end of the host do not matter.
- The path matches whole parts only. `/acme-org` matches `/acme-org/repo`, but not `/acme-org2`. Capital letters count.
- Steps such as `..` are worked out first, also when written as `%2e%2e`.
- Some paths cannot be worked out safely, for example one with `..%2F`. Then the first rule for that host decides. A rule without a path takes the link. At a rule with a path, the router stops, and the link is handled as if there were no rules. No lower rule takes it, also when no profile of that rule is installed.
- There are no wildcards (`*`) and no regular expressions.

You can paste a web address in the app. Only its host and path are stored. User names, ports, queries and fragments are refused.

### Links that arrive while the switcher is open

- A link with the same choices, in the same order, joins that switcher. It opens in the profile you choose.
- A link that needs no switcher waits until the open one closes, so it cannot take the keyboard. It opens in the profile it had when you clicked it.
- A link with other choices waits for its own switcher.
- Escape drops only the links of the switcher you see.
- A copy takes only the links of the switcher you see. A link that joins while the tick shows is copied too.

When a switcher closes, its links are handed over first. The links that need no switcher follow, in the order you clicked them. Then the next switcher opens.

A new link that needs a switcher can open the next one sooner, while links are still being handed over. The window of a profile can then take the keyboard from that switcher.

### The rules file

Each line holds the word `site`, the site and one or more profile names, with a tab between them. This example has one profile in the first rule and two in the second.

```
site	github.com/acme-org	Work
site	example.com	Personal	Client A
```

A line that cannot be read is skipped. While there is one, the app changes no rules, so that line is not lost. The same holds when the whole file cannot be read. Correct the file by hand, or remove it.

The file can hold up to 1 MB (1,048,576 bytes). A larger file is not read at all. The router reads the file at every link, so a change counts at the next one. It only works the rules out again when the text has changed. The other small files keep their limit of 4096 bytes.

### Import and export rules

In the app, "Export…" saves all rules in a CSV file. "Import…" adds the rules in a CSV file. Numbers and Excel can edit CSV files.

Each row is one rule, in the order of the list. The first cell is the site. Each next cell is one profile, in the order of the rule. Rows can have different lengths. There is no header row.

```
github.com/acme-org,Work
example.com,Personal,Client A
```

The export follows RFC 4180, the usual description of CSV. It uses commas, and quotes around a cell where needed. A cell with a semicolon gets quotes too.

- Import adds the new rules at the end of the list. It never replaces or removes a rule.
- A row that is exactly the same as a rule already in the list is skipped. So a second import of the same file adds nothing. Such a rule would never be used, because the first match wins.
- Only the rules from before the import count for this. Rows that repeat each other inside the file are all added, so an export and its import give the same rules.
- One bad row stops the whole import. Nothing is changed, and the message names the row. Empty rows count too, as in a spreadsheet.
- The rows follow the same checks as the list in the app and the rules file. A header row is refused, because it holds no site.
- A profile that is not on this Mac is allowed. It is shown as "(missing)" and left out when a link is opened.
- Empty cells at the end of a row and rows with only empty cells are ignored. An empty cell before a profile is an error.
- The file must be UTF-8 text of at most 1 MB. A symbolic link is refused. With the new rules, the rules file must not become larger than 1 MB either.
- The app changes and exports no rules while the rules file has a line that cannot be read. The same holds when the file changed after the app read it.

Some versions of Excel use semicolons between the cells. Import reads commas and semicolons, but one file must use the same one throughout. A path can hold both, but a profile name cannot. So the last one on each line, before the last profile, shows which one is used. Import goes by most of the lines, and by commas when it is a tie. A row with the other one is refused.

A spreadsheet can change a profile name that looks like a number or a date. For example, `007` can become `7`. Set those cells to text before you type or import such a name, and check the file before you import it.

### What the log says

The `rule` field in `router/last-click` and `router/router.log` holds one of three words. The site and the path of a rule are never logged.

| Field | What it means |
| --- | --- |
| `rule=site` | A rule was used. |
| `rule=none` | No rule matched, or the router stopped at a path that cannot be worked out safely. |
| `rule=missing-profile` | A rule matched, but none of its profiles is installed. No other rule was used. |

### Not yet seen on a real Mac

Some uses of rules have only passed their tests. See [Project status](project-status.md#not-yet-seen-on-a-real-mac).

## Settings

The Links pane of the app sets all four. They are small text files in `~/Library/Application Support/BraveProfiles/router/`. You can also write them by hand.

| File | What it holds |
| --- | --- |
| `default-copy` | One profile name, for example `Work`. |
| `order` | One profile name per line. These come first in the switcher, in this order. |
| `rules` | One rule per line. See [the rules file](#the-rules-file). |
| `switcher-seconds` | One number from `0` to `5`, for example `1.5`. `0` switches the panel off. Anything else means `5`. |
