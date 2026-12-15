<p align="center"><img src="website/assets/icon-512.png" width="104" alt="GlanceDict app icon"></p>

<h1 align="center">GlanceDict</h1>

<p align="center"><em>/ˈɡlɑːns dɪkt/</em> · 一眼词典</p>

<p align="center">A menu-bar dictionary for the Mac.<br>
Press a shortcut, read the sense, go back to what you were doing.</p>

<p align="center"><strong>English</strong> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a></p>

<p align="center">
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-1B365D">
  <img alt="MIT license" src="https://img.shields.io/badge/license-MIT-AD5B2C">
  <img alt="No tracking" src="https://img.shields.io/badge/tracking-none-2F7A4B">
</p>

![The GlanceDict main window and floating panel over a green desktop](docs/images/hero.png)

## The idea

Dictionaries on the Mac tend to grow into study platforms: feeds, streaks, rankings, an assistant
that wants to talk. GlanceDict only looks words up. It lives in the menu bar, opens where your
cursor is, and closes as soon as you have read the sense.

No account, no ads, no AI, no analytics. Accessibility is needed only for the shortcuts that read
other apps, and notifications only if you turn on the review reminder.

## Look up without leaving the app

| Trigger | Default | What happens |
|---|---|---|
| Selected text | `⌥D` | Reads the selection through Accessibility. A word goes to the dictionary, a sentence to translation |
| Double copy | `⌘C` `⌘C` | Looks up what you just copied. The app checks that the copy really came from this double press |
| Input field | `⌥A` | Opens the panel with the search field focused. Works without any permission |
| Selection icon | off | A small icon appears after you select text with the mouse; click it to look up |
| URL scheme | — | `glancedict://lookup?q=glance`, for Shortcuts, Raycast or PopClip |

If a copy cannot be verified, the panel shows the text and waits for Return instead of querying
someone else's clipboard. Every shortcut can be changed in Settings.

## Three sources, one entry

- **Online** (`dict.youdao.com`) for English–Chinese and Chinese–English entries, examples and
  sentence translation. No key, no account; if the endpoint is down the panel says so and falls
  back to the offline sources.
- **macOS dictionaries** through Dictionary Services: the Oxford dictionaries already installed on
  your Mac, read in place and never copied into the app.
- **ECDICT** offline: about 90,000 English–Chinese entries in 17 MB, bundled so a word still resolves
  on a plane or with Wi-Fi off.

The headword, phonetics, senses and examples share one type scale, so switching sources does not
make the page jump around.

## Keep the words worth keeping

![Vocabulary cards and a review card](docs/images/vocabulary.png)

Favourite a word and it lands in the vocabulary book, where tags and a filter by word or meaning
keep it findable. Review uses increasing intervals (1, 2, 4, 7, 15 and 30 days by default) with
three grades; each word can be rescheduled by hand, and the back of a card shows the dictionary
example you last read.

Everything exports: CSV, TSV for Anki, direct push into an open Anki through the AnkiConnect
add-on, or one memo per word to your own flomo endpoint.

The review page ends with the last 12 weeks as an ink heatmap. Click a day to see what you reviewed
then.

## Status

- **1.2.0** is the release you can download today: signed with a Developer ID, notarised by Apple,
  free.
- **2.0** is the current line: the same Mac app with the 2.0 review and storage fixes. 2.0.0
  (Build 31) is available as a pre-release, not as an automatic update.
- The interface is Simplified Chinese. An English interface is not available yet.
- This repository contains the **macOS app only**. The iPhone app is not open source and is not
  part of this repository.

## Install

Download 1.2.0 from [glancedict.heyblaine.com](https://glancedict.heyblaine.com/) — open the DMG,
drag GlanceDict into Applications, then grant Accessibility on first launch if you want `⌥D`, double
copy and the selection icon.

**2.0.0 (Build 31)** is attached to [Releases](https://github.com/blainehuang1028/GlanceDict/releases)
as a pre-release, signed and notarised. The website still serves 1.2.0, and the app's own update feed
does not offer the pre-release. Building from source is described below.

**Updates.** The app checks its own feed once a day with Sparkle and offers a newer build when the
feed has one. 1.2.0 (Build 30) is the current entry; the feed's EdDSA signature matches the key
compiled into the app, and the DMG it points to is notarised by Apple.

## Build from source

Requirements: macOS 15 or later, Xcode 16 or later, and
[XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
git clone https://github.com/blainehuang1028/GlanceDict.git
cd GlanceDict
xcodegen generate
```

`project.yml` is the source of truth; `GlanceDict.xcodeproj` is generated and committed so the
project opens without XcodeGen.

```sh
./tools/dev.sh          # signed Release build, installed to /Applications and launched
./tools/dev.sh test     # unit tests
./tools/dev.sh debug    # signed Debug build, launched from build/DerivedData
```

Building for distribution needs your own team's signing, an iCloud container and the CloudKit
entitlement. Replace `DEVELOPMENT_TEAM`, the bundle identifier and the entitlements in `project.yml`
before signing with your account; `docs/MAINTAINING.md` describes the release steps.

## Project layout

| Path | What lives there |
|---|---|
| `GlanceDict/App` | Entry point, menu-bar item, coordinator, settings, Sparkle updater, review reminder |
| `GlanceDict/Input` | Hot keys, the double-copy tap, selection reading, the selection icon |
| `GlanceDict/Lookup` | Query classifier, Youdao client, persistent cache, system dictionary, ECDICT, merging |
| `GlanceDict/Data` | SwiftData models, record store, review schedule and statistics, export, AnkiConnect and flomo |
| `GlanceDict/UI` | Design tokens, shared components, main window, floating panel, settings, review |
| `GlanceDictTests` | Unit tests |
| `design/` | Design notes, app icon, social cards and their build scripts |
| `website/` | The public site at glancedict.heyblaine.com |
| `tools/` | Build, backup and release scripts |

The app's behaviour in detail is in [`docs/INTERNALS.md`](docs/INTERNALS.md); the visual system is in
[`design/DESIGN.md`](design/DESIGN.md).

## Privacy

Lookups you make online go to the third-party dictionary service; records, vocabulary and review
progress stay on your device and, if you turn sync on, in your own iCloud. There is no analytics,
no account and no server of ours. [`PRIVACY.md`](PRIVACY.md) spells out each case.

## License

[MIT](LICENSE) © 2026 Blaine Huang, covering the macOS source in this repository. Bundled fonts, the
ECDICT subset and the Sparkle framework keep their own licenses — see
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md). The iPhone app is not included and is not covered
by this license.

The app queries `dict.youdao.com` and reads the dictionaries installed on your Mac. Neither is
redistributed here, and Youdao's own terms govern those requests.

Thanks to [ECDICT](https://github.com/skywind3000/ECDICT) for the offline word list, to the
Newsreader project for the type, to [Sparkle](https://sparkle-project.org/) for updates, and to
Alexander Lunyov on Unsplash for the background photograph.
