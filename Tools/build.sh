#!/bin/sh
# Builds GPeeks.app in the root of the repository. Needs only the Xcode command line tools; the app icon
# (Design/AppIcon.icon, made with Icon Composer) is compiled only where full Xcode is installed, since
# actool comes with that. Without it the app is built with the generic icon.
#
# Tools/build.sh --test-hooks  builds GPeeksTest.app instead, with the code marked #if TESTHOOKS:
#                           an app of its own, with settings of its own, that a test can drive
#                           (Tools/uitest). An optimised build like the normal one, so that
#                           what is measured is what is shipped. GPeeks.app stays as it is.
set -eu
cd "$(dirname "$0")/.."

FLAGS=""
APP=GPeeks.app
if [ "${1:-}" = "--test-hooks" ]; then
    # A build folder of its own: else each kind of build would compile everything anew.
    FLAGS="-Xswiftc -DTESTHOOKS --scratch-path .build/test-hooks"
    APP=GPeeksTest.app
fi

# shellcheck disable=SC2086
swift build -c release $FLAGS
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
# shellcheck disable=SC2086
cp "$(swift build -c release $FLAGS --show-bin-path)/GPeeks" "$APP/Contents/MacOS/GPeeks"
cp Info.plist "$APP/Contents/Info.plist"
if [ "$APP" = GPeeksTest.app ]; then
    # Another app to the system: its own settings, and no file is opened with it by a double click.
    plutil -replace CFBundleIdentifier -string local.gpeeks.viewer.test "$APP/Contents/Info.plist"
    plutil -replace CFBundleName -string "GPeeks Test" "$APP/Contents/Info.plist"
    plutil -replace CFBundleDisplayName -string "GPeeks Test" "$APP/Contents/Info.plist"
    plutil -remove CFBundleDocumentTypes "$APP/Contents/Info.plist"
fi
mkdir -p "$APP/Contents/Resources"
cp -R Resources/. "$APP/Contents/Resources/"
# The icon: Assets.car for macOS 26 and later, AppIcon.icns for older systems. Info.plist names both.
if xcrun --find actool >/dev/null 2>&1; then
    ICONS=$(mktemp -d)
    xcrun actool Design/AppIcon.icon --compile "$ICONS" --app-icon AppIcon --platform macosx --target-device mac \
        --minimum-deployment-target 14.0 --output-partial-info-plist "$ICONS/partial.plist" >/dev/null
    # actool can end without an error and without a result.
    if [ -f "$ICONS/Assets.car" ] && [ -f "$ICONS/AppIcon.icns" ]; then
        cp "$ICONS/Assets.car" "$ICONS/AppIcon.icns" "$APP/Contents/Resources/"
    else
        echo "warning: actool made no icon; the app has the generic one" >&2
    fi
    rm -rf "$ICONS"
else
    echo "warning: no actool (full Xcode needed): the app has the generic icon" >&2
fi
codesign --force --sign - "$APP"
echo "Built $APP"
