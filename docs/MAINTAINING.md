# Maintaining

Notes for whoever cuts a release. Everything here happens on a Mac with Xcode and the project's
signing identity; nothing is automated in CI yet.

## Version and build numbers

Both targets read `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` from `project.yml`. Change them
there, never in the generated `GlanceDict.xcodeproj`, then regenerate:

```sh
xcodegen generate
```

The app reports the pair in Settings › 通用. Build numbers only go up.

## Checks before a release

```sh
./tools/dev.sh test        # macOS unit tests
```

Anything that touches storage, sync, the selection path or export deserves a run on real hardware
too: the Accessibility tap, clipboard ownership and CloudKit behave differently on a device.

If the SwiftData schema changed, back up first (`./tools/backup.sh`) and test opening an existing
store with the new build before shipping it. A schema change that drops records is not a downgrade
path.

## Mac release

1. Bump the version, build a signed Release with `./tools/dev.sh`, and check the app in
   `/Applications` by hand: lookup, panel, review, export, update check.
2. Package the DMG with `./tools/package-dmg.sh` (Developer ID signing and notarisation; the script's
   header has the exact steps).
3. Publish the update feed: put the DMGs in `build/sparkle-updates/` and run `./tools/appcast.sh`
   with the EdDSA private key available. The feed and the DMGs must land on the same server path, and
   the download URL in `website/index.html`, `website/llms.txt` and the feed must agree.
4. Attach the same DMG to a GitHub Release and publish it, so the repository carries the build too.
   A release is only published after the DMG passes notarisation and the feed signature verifies.
5. Copy the changed files from `website/` to the server, then verify over HTTPS: the page, the feed,
   `llms.txt`, the privacy page and the DMG hash.

The EdDSA key and the notarisation credentials stay off the repository.

## Website and marketing assets

`website/` is a static site: `index.html`, `privacy/`, `sitemap.xml`, `robots.txt`, `llms.txt`, the
appcast and the assets it references. Keep the download links, the version string and the shop window
copy in step with the build.

Social cards are generated, not hand-made:

```sh
python3 design/social-v3/build.py      # needs Google Chrome for the headless render
```

Card copy lives in `design/social-v3/cards.json`; the layout and palette in `card.css`. The same
palette and type are used by the README images under `docs/images/`, generated from
`design/readme/build.py`.

## Repository layout of the notes

- `docs/INTERNALS.md` describes the app's behaviour in detail. Update it when behaviour changes.
- `docs/PRD.md`, `docs/ROADMAP.md` and `design/DESIGN.md` hold the product and visual intentions.
- Release logs, server details and scratch reviews stay on the release machine and are ignored by
  Git on purpose.
