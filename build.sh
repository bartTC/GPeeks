#!/bin/sh
# Builds GPeeks.app in this directory. Needs only the Xcode command line tools; the app icon
# (AppIcon.icon, made with Icon Composer) is compiled only where full Xcode is installed, since
# actool comes with that. Without it the app is built with the generic icon.
#
# ./build.sh --test-hooks   also compiles the code marked #if TESTHOOKS: helpers for measuring,
#                           such as a map that zooms by itself. An optimised build like the
#                           normal one, so that what is measured is what is shipped.
set -eu
cd "$(dirname "$0")"

FLAGS=""
if [ "${1:-}" = "--test-hooks" ]; then
    FLAGS="-Xswiftc -DTESTHOOKS"
fi

# shellcheck disable=SC2086
swift build -c release $FLAGS
APP=GPeeks.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
# shellcheck disable=SC2086
cp "$(swift build -c release $FLAGS --show-bin-path)/GPeeks" "$APP/Contents/MacOS/GPeeks"
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp -R Resources/. "$APP/Contents/Resources/"
# The icon: Assets.car for macOS 26 and later, AppIcon.icns for older systems. Info.plist names both.
if xcrun --find actool >/dev/null 2>&1; then
    ICONS=$(mktemp -d)
    xcrun actool AppIcon.icon --compile "$ICONS" --app-icon AppIcon --platform macosx --target-device mac \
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
