# Contributing

Thanks for taking a look. GlanceDict is a small app on purpose, and that shapes what fits here.

## What fits

- A bug in lookup, the floating panel, the review schedule, sync or export.
- A smaller, faster or more correct way to do something the app already does.
- A fix to the Chinese copy where it is wrong or clumsy.
- Accessibility gaps: larger type, VoiceOver, contrast, hit targets.

## What usually doesn't

- New AI features, feeds, streak counters, social features or accounts. The product principle is that
  the app stays light: look a word up, read it, get back to work.
- Analytics, tracking or a server of our own.
- Broad refactors that arrive without a bug or a behaviour behind them.
- Renaming things across the project for taste alone.

If you are unsure, open an issue and ask before writing a lot of code.

## Build and test

```sh
brew install xcodegen
xcodegen generate
./tools/dev.sh test     # macOS unit tests
```

See [docs/MAINTAINING.md](docs/MAINTAINING.md) for signing and release details.

## Code

- Swift, SwiftUI first, AppKit where the platform needs it. Match the structure in `GlanceDict/`:
  the lookup pipeline in `Lookup`, storage in `Data`, presentation in `UI`.
- Design tokens live in `GD` (`GlanceDict/UI/Theme.swift`). Use them instead of new colours or sizes;
  the type scale is shared by every dictionary source so the page does not jump between them.
- Strings are Chinese and live at their use site, as the rest of the app does.
- Errors are shown where they happen, with a way to retry. Do not swallow a failure into an empty
  list or a silent default.
- User text, network responses and stored records are real boundaries: validate there. Internal
  calls do not need defensive layers.

## Pull requests

- Say what was wrong, what you changed and how you checked it. A screenshot or a short recording for
  anything visual.
- Keep unrelated changes out. One fix per pull request.
- Tests: extend an existing test file when the behaviour is testable. A bug fix is worth one test
  that fails without it.
- Chinese or English is fine.

## Issues

Use the templates. For a lookup bug, include the word or sentence, the source you had selected and
what you expected; for a crash, the build number from Settings › 通用. Please report security
problems privately as described in [SECURITY.md](SECURITY.md).
