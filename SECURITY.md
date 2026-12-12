# Security policy

## Reporting a problem

Write to **blainehuang@outlook.com** with "GlanceDict security" in the subject. Please do not open a
public issue for a vulnerability.

Include the build number (Settings › 通用), the macOS version, what an
attacker could do and the steps that show it. A proof of concept helps.

This is a one-person project, so there is no bounty and no guaranteed response time. Reports are read
and answered as soon as possible, usually within a week; a fix ships in the next build.

## Supported versions

| Version | Supported |
|---|---|
| 2.0 (current line) | Yes |
| 1.2.x (Mac) | Fixes for reported security problems only |

## Scope

In scope: the app's handling of clipboard and selected text, the Accessibility event tap, the local
store and its iCloud mirror, the `glancedict://` URL scheme, the export paths (CSV, TSV, AnkiConnect,
flomo) and the update feed.

Out of scope: problems that need a jailbroken or already-compromised device, findings in Youdao's
servers or Apple's frameworks, and reports that only show a missing hardening setting with no way to
exploit it.

## What the app already assumes

- The Accessibility permission is powerful by nature. GlanceDict uses it to read the selection and to
  notice a double ⌘C; text it reads is used for the lookup you asked for.
- Records live in `~/Library/Application Support/GlanceDict/`, and in the user's own iCloud private
  database when sync is on.
- The flomo endpoint is a user secret, stored in the macOS Keychain.
- There is no server of ours, no account system and no analytics.
