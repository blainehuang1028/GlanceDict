# GlanceDict

A lightweight macOS menu-bar dictionary written in SwiftUI. It covers English–Chinese, Chinese–English and English–English lookups plus sentence translation. There are no AI features. Requirements live in [PRD.md](PRD.md). The 1.1–1.3 design review is in [DESIGN_REVIEW.md](DESIGN_REVIEW.md).

## Usage

| Trigger | Default | What it does |
|---|---|---|
| Double copy | ⌘C ⌘C | Looks up the clipboard. Short text goes to the dictionary, longer text is translated |
| Selected text | ⌥D | Reads the selection through Accessibility, falling back to a simulated ⌘C |
| Input field | ⌥A | Opens the panel with the search field focused |
| Selection icon | off | Shows a small icon after a mouse selection; enable it in 设置 › 查词方式 |
| URL scheme | — | `glancedict://lookup?q=word`, for Shortcuts, Raycast or PopClip |

The main window has a sidebar with 查词, 历史, 生词本 and 复习, and a gear at the bottom that opens 设置 as a page of the same window. The lookup page starts with a search box and recent words; a result shows the entry in a labelled grid, with a picker to switch between Youdao/offline, Oxford English and Oxford bilingual. The floating panel lists the same sources in a 64 pt rail, moves only by its top bar, and can open the current word in the main window. The vocabulary book filters by word or meaning and by tag; tags are added and removed from a card's context menu (标签). The Anki export can narrow to chosen tags, pushes notes straight into a deck through the AnkiConnect add-on when Anki is open, and exports a separate TSV file (its own menu item; when Anki cannot be reached the sheet shows an error with 重试) whose tags column Anki imports as note tags. CSV export (menu item 「CSV 文件…」) is also available and, like Anki, TSV and flomo, covers the whole vocabulary. The back of a review card shows the dictionary example from the word's newest lookup, English and Chinese on separate lines with the word highlighted, labelled 词典例句. Review uses configurable increasing intervals with three recall grades. When nothing is due, the review page shows the last 12 weeks of reviews as an ink heatmap titled 「最近 12 周复习了 N 个词」; clicking a day lists that day's words beside the grid, and clicking a word shows its meaning. There is no hover card and no review count or grades in the list. An optional daily reminder (设置 › 复习 › 提醒, off by default) sends one notification at a chosen time when words are due. 主窗口 › 设置 has five groups switched in the title row: 通用 (version, updates, launch at login, Dock icon, and 全局字体大小 with a live sample entry; it scales all app text and the embedded dictionary pages), 查词方式, 权限 (a granted or not-granted card with 打开系统设置 and 重新启动), 复习, and 词典与同步. ⌘, and 设置… in the menu bar open the same page. A four-step guide (welcome, permissions, lookup shortcuts, and start) opens on first launch and again from 使用指南… in the menu. It uses the same paper palette, serif headings and ink buttons as the main window. Lookup results in both the main window and floating panel use a custom 3 pt scroll thumb (5 pt on hover), with a wider drag target, native wheel/trackpad scrolling and accessibility increment/decrement actions.

The UI follows [design/DESIGN.md](../design/DESIGN.md). Shared colors and semantic reading/control sizes live in `GD` in `UI/Theme.swift`. `ActionButtonStyle` gives primary, secondary and outline actions identical capsule geometry at each size. Youdao and both Oxford dictionaries share `GD.Reading` for headword, definition, phonetic and example sizes. Serif text uses the bundled Newsreader font (SIL OFL, `GlanceDict/Resources/Fonts/OFL.txt`) with Songti SC for Chinese.

## Sources

- Youdao web endpoints (`dict.youdao.com`) for dictionary entries and translation. They are unofficial, need no key, and may break when Youdao changes them; the panel then says "有道不可用" and shows offline results.
- macOS dictionaries through private DictionaryServices calls: New Oxford American Dictionary.
- A trimmed copy of [ECDICT](https://github.com/skywind3000/ECDICT) (MIT), about 90k entries in 17 MB, for offline fallback and inflections; it is also a selectable source next to Youdao and Oxford. Rebuild it with `python3 -I tools/build_ecdict.py ecdict.csv GlanceDict/Resources/ecdict.sqlite 60000`.

## Building

The Xcode project is generated with XcodeGen from `project.yml`.

```sh
./tools/dev.sh            # signed Release build, installed to /Applications and launched
./tools/dev.sh test       # unit tests
./tools/dev.sh debug      # signed Debug build, launched from build/DerivedData
```

Every build is signed with the team's Apple Development certificate (`-allowProvisioningUpdates`), which carries the `iCloud.com.blaine.glancedict` CloudKit container and keeps the same code signature across builds, so macOS remembers the Accessibility grant. Use the copy in /Applications day to day. Installation replaces the entire bundle after validating its signature and preserves the previous app under `build/install.*/Previous.app`, avoiding stale Debug files inside the Release bundle. Launching the binary from a terminal makes it inherit the terminal's permissions, so the permission status it reports is wrong.

Data lives in `~/Library/Application Support/GlanceDict/GlanceDict.store`. Quit the app and run `./tools/backup.sh` before installing a build with a schema change; it copies the store with its `-wal`/`-shm` companions and verifies the copy. Restore steps and the downgrade caveat are in [BACKUP.md](BACKUP.md). 主窗口 › 设置 › 词典与同步 offers iCloud sync (on by default); changing it takes effect after relaunch and retains local records. Its status card shows whether sync is on, the last successful sync, the local record and vocabulary counts, and any sync failure. History and vocabulary render 30 records at a time with load-more controls. SwiftData queries still load the full collection for statistics and export; this is UI pagination, not database cursor pagination.

Review uses increasing intervals of 1, 2, 4, 7, 15 and 30 days by default, inspired by the forgetting curve. Intervals are adjustable, and upcoming/reviewed lists offer per-word rescheduling. Changing intervals affects subsequent grades, preserving existing due dates.

Permissions: Accessibility. Double-copy uses a listen-only CGEvent tap; if macOS refuses to create it, the app reports the failure and asks you to check Accessibility and Input Monitoring. Double ⌘C, ⌥D and the selection icon all depend on it; ⌥A works without it.

## Layout

```
GlanceDict/App       entry point, menu bar, Sparkle updater, coordinator, settings keys, review reminder
GlanceDict/Input     hot keys, double-⌘C tap, selection reading, selection icon
GlanceDict/Lookup    classifier, Youdao client, persistent WordLookupCache, system dictionary, ECDICT, merging
GlanceDict/Data      SwiftData models, record store, review schedule and stats, history filter and selection, TSV export, AnkiConnect and flomo clients
GlanceDict/UI        design tokens (Theme), shared components, onboarding, and the views below
  LibraryView          main window: sidebar and page switching
  SettingsView         设置 page, group picker and shared rows/cards; groups in SettingsInput, SettingsPermissions,
                       SettingsSources, SettingsFlomo and SettingsReminder (复习 › 提醒)
  LookupPage           查词 page: home and result bar
  LookupView           floating panel
  LookupContentView    source rail (panel) or picker (page) around the result
  DictionaryScrollbar  custom scroll thumb over native SwiftUI scrolling
  DictionaryHTMLView, DictionaryHTMLStyle  XHTML normalization and shared Oxford typography
  ReviewSettings, ReviewDateSheet          interval editor and per-word scheduling
  LookupResultView     result states, translation, system dictionary, panel footer
  WordEntryView        a dictionary entry in page or panel layout
  HistoryView, VocabularyView, ReviewView
  ReviewHeatmap        复习 page, under the done state: 12-week heatmap and the chosen day's words
  VocabularyExportSheet 生词本 › 导出: tag choice, AnkiConnect push, TSV, flomo push
  VocabularyTagsSheet   生词本 › 标签菜单 › 管理标签…: rename, merge and delete tags on every word
GlanceDict/Resources app icon, ECDICT, Newsreader fonts
GlanceDictTests      unit tests
tools                ECDICT trimming, icon rendering, build script (dev.sh), backup (backup.sh), appcast (appcast.sh)
website              官网 glancedict.heyblaine.com：index.html 页面，assets/site.css 样式，assets/site.js 浮窗演示和交互
```

Version numbers are owned by `project.yml`: `MARKETING_VERSION` is the release version and `CURRENT_PROJECT_VERSION` is the build number. Increment the build number for each delivered build, including releases with the same version. `Info.plist`, 主窗口 › 设置 › 通用 and the menu-bar menu use those same values. Keep the bundle identifier, signing identity and `/Applications/GlanceDict.app` path stable across updates; do not reset Accessibility permissions as part of installing a new version.

## Updates

Sparkle 2 (`sparkle-project/Sparkle`, Swift Package Manager) checks, downloads
and installs updates. `AppUpdater` starts it at launch and backs the menu-bar
and 主窗口 › 设置 › 通用 › 版本更新 items. Info.plist carries the feed
(`https://glancedict.heyblaine.com/appcast.xml`) and the EdDSA public key; the
private key lives in the login keychain with an export at
`~/.config/glancedict/sparkle-ed25519-private.key` (outside the repo; losing it
means rotating keys with a Developer ID-signed release). `SUEnableAutomaticChecks`
is on, so installed copies check once a day in the background without prompting.

To publish an update:

1. Increment `CURRENT_PROJECT_VERSION` in `project.yml`.
2. Notarize and package the DMG as above, then copy it into `build/sparkle-updates/`.
3. Run `./tools/appcast.sh`: it signs the archive, writes
   `build/sparkle-updates/appcast.xml` and copies it to `website/appcast.xml`.
4. Upload the DMG to `/download/` and `appcast.xml` to the site root in the same
   release directory.
5. On a Mac running the previous build, use 检查更新… and confirm the alert,
   download and relaunch. `log stream --predicate 'process == "GlanceDict"'`
   prints Sparkle's decisions, including signature and length failures.

`/download/` files are versioned by build, so Nginx marks them
`Cache-Control: public, max-age=31536000, immutable` and Cloudflare's edge caches
them (`cf-cache-status: HIT`). Never overwrite a published DMG with the same file
name: publish a new build number, otherwise stale copies stay cached at the edge
until purged.

Sparkle compares `CFBundleVersion`, so every published build must be higher than
the last. The new app must keep the same signing team; the update replaces
`/Applications/GlanceDict.app` in place, which preserves the Accessibility grant.
Builds up to 25 shipped without Sparkle, so those users install Build 26 by hand
once; afterwards updates arrive in-app.

## Personal DMG

Run `./tools/package-dmg.sh` to package the verified `/Applications/GlanceDict.app`
(or pass a different app path). It preserves the app's existing signature and
writes `build/GlanceDict-<version>-<build>.dmg`. The first run creates an isolated
Python environment with `ds-store==1.3.3` for Finder metadata. Swift/AppKit renders
the Retina background from the existing brand typography; `tools/dmg-layout.py`
sets the background and drag-to-Applications layout without controlling Finder.
`tools/dmg-bookmark.swift` uses Foundation to encode the background bookmark;
packaging mounts under `/Volumes` so metadata does not refer to a developer home directory.
The script refuses to overwrite an existing deliverable and retains staging files
under `build/`. This personal package is not notarized for public distribution.

Successful online word entries are cached locally under
`~/Library/Caches/com.blaine.glancedict/words/`. Repeated lookups, including after
relaunch, reuse the full entry without requesting Youdao again; simultaneous
lookups for the same word share one request. Case and query language are distinct.
Errors and empty entries are not cached. Existing history summaries cannot seed
complete entries: each old word needs one successful lookup. Sentence translation
and pronunciation audio are not cached. System dictionaries remain local and live.
The cache has no automatic expiry or refresh control in this version; macOS may
purge its Caches directory. It is not synced through iCloud.

For a public Developer ID release, export an archive with the existing
`build/release/export.plist`, package the exported app, then sign, notarize and
staple the DMG. Before publishing, check the final app's Production CloudKit
entitlements and deploy schema changes for `iCloud.com.blaine.glancedict` in
CloudKit Console. A successful notarization does not deploy the CloudKit schema.
Verify the final mounted background bookmark, Gatekeeper acceptance, real private
CloudKit writes/reads, and the SHA-256 of the website download. Keep cross-device
sync as a separate acceptance check; unit tests alone do not prove it works.
