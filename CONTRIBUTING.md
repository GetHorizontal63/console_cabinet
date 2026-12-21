# Contributing

Most changes are to [`catalog/catalog.json`](catalog/catalog.json): fixing a broken link, adding an emulator, or adding a console.

## Hard rules

Pull requests that break these are closed without review:

1. **No ROMs, keys or BIOS files, and no links to them.** That includes ROM sites, "BIOS packs", key dumps and mirrors.
2. **Emulators come from their official source only:** the project's own GitHub/Forgejo releases, F-Droid, the Play Store, or the project's own website. No re-uploads or mirrors.
3. **Firmware comes only from the console maker's own servers** (for example `*.update.playstation.net`). If the maker doesn't publish it, it's a user file.
4. **User files** (keys, BIOS, dumped firmware) never carry a URL. They describe how users dump the file from their own console.
5. **No RomM or other game-server addresses in the catalog.** Users enter their own server in the app.

`python tool/validate_catalog.py` checks these, along with the domain allowlist. CI runs it on every pull request.

## Adding a domain

Emulator download domains are allowlisted in `tool/validate_catalog.py`. To add one, say in the pull request why it's the project's official source (for example, a link from the project's README).

## Checklist for a catalog change

- [ ] `python tool/validate_catalog.py` passes
- [ ] For release sources, the `asset` regex matches the current release file and not installers, debug builds or symbol files
- [ ] `flutter test` passes (it checks known asset names against the patterns)
