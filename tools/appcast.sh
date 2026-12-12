#!/bin/zsh
# Regenerate website/appcast.xml from the release DMGs kept in build/sparkle-updates.
# Sparkle's tool signs every archive with the EdDSA private key and writes the
# feed; upload the feed and the DMGs to the same /download/ path afterwards.
set -euo pipefail
cd "$(dirname "$0")/.."

generator=build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast
[[ -x $generator ]] || { echo "Missing $generator. Build once with tools/dev.sh first." >&2; exit 1; }

key=${SPARKLE_PRIVATE_KEY:-$HOME/.config/glancedict/sparkle-ed25519-private.key}
[[ -r $key ]] || { echo "Missing EdDSA key $key. Export it with generate_keys -x." >&2; exit 1; }

archives=build/sparkle-updates
[[ -n "$(find $archives -maxdepth 1 -name '*.dmg' -print -quit 2>/dev/null)" ]] || {
  echo "No DMGs in $archives. Copy the notarized release DMGs there first." >&2; exit 1; }

# Keeping the feed next to the archives lets the tool reuse earlier items and
# write deltas against them; the website gets a copy.
"$generator" --ed-key-file "$key" \
  --download-url-prefix https://glancedict.heyblaine.com/download/ \
  --link https://glancedict.heyblaine.com/ \
  -o "$PWD/$archives/appcast.xml" \
  "$archives"
cp "$archives/appcast.xml" website/appcast.xml
echo "Wrote $PWD/website/appcast.xml"
