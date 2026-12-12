#!/bin/zsh
# One way to build GlanceDict, always signed with the team's Apple Development certificate.
# A stable signature keeps macOS permissions (Accessibility) valid across rebuilds; ad-hoc
# signatures change on every build and make macOS forget the grant.
#
#   tools/dev.sh            build Release, install to /Applications, relaunch   (default)
#   tools/dev.sh test       run the unit tests
#   tools/dev.sh debug      build Debug and run it in place of the installed copy
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME=GlanceDict
INSTALLED=/Applications/$APP_NAME.app
DERIVED=build/DerivedData
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

mkdir -p build && touch build/.metadata_never_index   # keep build copies out of Spotlight and Launchpad
xcodegen generate --quiet

xcbuild() {
  xcodebuild -project $APP_NAME.xcodeproj -scheme $APP_NAME -derivedDataPath $DERIVED \
    -allowProvisioningUpdates "$@" 2>&1 | awk '/error:|warning: .*\.swift|BUILD|TEST|Executed/'
}

# Build products must not compete with the installed app for glancedict:// URLs.
unregister_build_products() {
  find $DERIVED/Build/Products -maxdepth 2 -name "$APP_NAME.app" -exec $LSREGISTER -u {} \; 2>/dev/null || true
}

quit_running() {
  osascript -e "tell application id \"com.blaine.glancedict\" to quit" 2>/dev/null || true
  for _ in {1..20}; do pgrep -x $APP_NAME >/dev/null || return 0; sleep 0.2; done
  pkill -x $APP_NAME || true
}

case "${1:-install}" in
  install)
    xcbuild -configuration Release build
    # Stage a complete bundle: overlaying an old app leaves obsolete Debug dylibs
    # behind, invalidating the Release resource seal and macOS permission checks.
    installation=$(mktemp -d build/install.XXXXXX)
    ditto $DERIVED/Build/Products/Release/$APP_NAME.app "$installation/$APP_NAME.app"
    codesign --verify --deep --strict "$installation/$APP_NAME.app"
    quit_running
    if [ -e "$INSTALLED" ]; then
      $LSREGISTER -u "$INSTALLED"
      mv "$INSTALLED" "$installation/Previous.app"
    fi
    mv "$installation/$APP_NAME.app" "$INSTALLED"
    unregister_build_products
    $LSREGISTER -f $INSTALLED
    open $INSTALLED
    echo "Installed $INSTALLED"
    ;;
  test)
    xcbuild -configuration Debug test
    unregister_build_products
    ;;
  debug)
    xcbuild -configuration Debug build
    quit_running
    open $DERIVED/Build/Products/Debug/$APP_NAME.app
    echo "Running the Debug build. Run tools/dev.sh to go back to the installed copy."
    ;;
  *)
    echo "usage: tools/dev.sh [install|test|debug]" >&2; exit 2 ;;
esac
