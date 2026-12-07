# Rules for agents and contributors

## Principles

1. No ad hoc additions. Every piece has a clear place in the design.
2. Think the architecture through before building.
3. Code is easy to read: small functions, plain names.
4. No overcomplexity. Add a type or layer only when it is needed now.
5. Security first.
6. Use standard, broadly accepted conventions wherever one exists.

## Hard rules

- Swift where possible. No shell scripts in the product. The `Makefile` is the only build entry.
- Never run anything through a shell. Call system tools by fixed absolute path with an argument list.
- No `sudo`, no `eval`, no new network hosts.
- Nothing unverified is ever installed or swapped in. Every failure is logged and shown to the user.
- No code comments. Names and structure carry the meaning. Explanations go in `docs/`.
- No test switches or environment overrides in shipped code. Tests pass in their own folders and fakes.
- The folders and identifiers on the user's Mac do not change. Profile data is never moved or deleted without the user typing a confirmation.
- Nothing private in the repository: no personal names, no home paths, no company names or logos. Examples use "Work", "Personal" and "Client A".
- The app's own signing details stay out of the repository. That covers its certificate name, team id, Apple ID and notary profile name. The `Makefile` reads them from environment variables. Passwords and keys stay in the keychain.
- User-facing text is plain English in short sentences, with British spelling ("colour").

## Commands

- `make build` builds the programs in `.build/release/`.
- `make test` runs the tests in `Tests/`.
- `make lint` runs only the repository rules in `Tests/RepositoryRulesTests`.
- `make app` builds the app in `dist/`.
- `make dmg` builds the app and its disk image in `dist/`.
- `make notarized-dmg` signs the disk image with the Developer ID and has Apple notarize it. `make release` puts it on the GitHub release. See `docs/app.md`.
- `make walkthrough` installs the app in `/Applications` and clicks through it. Only on a throwaway test Mac that has the file `~/.walkthrough-allowed`. See `docs/project-status.md`.

## Before you finish

- Run `make lint` and `make test` and say what you ran and what passed.
- Say plainly what you could not verify.
- Raise the version in `Sources/SplitterCore/Shared/ProductVersion.swift` in every pull request. Each merge into `main` is released.
- Update the page in `docs/` that covers what you changed.
