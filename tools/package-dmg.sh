#!/bin/zsh
# Package the installed, verified personal build without replacing its signature.
set -euo pipefail
cd "$(dirname "$0")/.."
app=${1:-/Applications/GlanceDict.app}
codesign --verify --deep --strict "$app"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
build=$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$app/Contents/Info.plist")
output="$PWD/build/GlanceDict-$version-$build.dmg"
[[ ! -e "$output" ]] || { echo "Already exists: $output" >&2; exit 1; }
[[ -x build/dmg-python/bin/python ]] || {
  # ds-store 1.3.3 needs Python 3.10+; macOS's /usr/bin/python3 is older.
  python=$(command -v python3.14 || command -v python3.13 || command -v python3.12 || command -v python3)
  "$python" -m venv build/dmg-python
  build/dmg-python/bin/pip install 'ds-store==1.3.3'
}
stage=$(mktemp -d "$PWD/build/dmg.XXXXXX")
mkdir "$stage/.background"
ditto "$app" "$stage/GlanceDict.app"
ln -s /Applications "$stage/Applications"
swift tools/dmg-background.swift "$stage/.background/background.png" GlanceDict/Resources/Fonts/*.ttf
hdiutil create -srcfolder "$stage" -volname 'GlanceDict' -fs HFS+ -format UDRW "$stage.writable.dmg" >/dev/null
mount="/Volumes/GlanceDict-Installer-$$"
hdiutil attach "$stage.writable.dmg" -mountpoint "$mount" -nobrowse >/dev/null
trap 'hdiutil detach "$mount" >/dev/null' EXIT
build/dmg-python/bin/python tools/dmg-layout.py "$mount"
hdiutil detach "$mount" >/dev/null
trap - EXIT
hdiutil convert "$stage.writable.dmg" -format UDZO -imagekey zlib-level=9 -o "$output" >/dev/null
hdiutil verify "$output"
shasum -a 256 "$output"
echo "$output"
