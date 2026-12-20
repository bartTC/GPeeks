#!/bin/sh
# Builds GPeeks.app in the root of the repository. Needs only the Xcode command line tools; the app icon
# (Design/AppIcon.icon, made with Icon Composer) is compiled only where full Xcode is installed, since
# actool comes with that. Without it the app is built with the generic icon.
#
# Tools/build.sh --test-hooks  builds GPeeksTest.app instead, with the code marked #if TESTHOOKS:
#                           an app of its own, with settings of its own, that a test can drive
#                           (Tools/uitest). An optimised build like the normal one, so that
#                           what is measured is what is shipped. GPeeks.app stays as it is.
# Tools/build.sh --release 0.2.0 57  builds GPeeks.app as it is published: for Apple silicon and Intel,
#                           with that version and build number, the hardened runtime and the Developer ID
#                           of the keychain (or SIGN_IDENTITY), ready for Tools/notarize.sh.
set -eu
cd "$(dirname "$0")/.."

FLAGS=""
APP=GPeeks.app
RELEASE=""
if [ "${1:-}" = "--test-hooks" ]; then
    # A build folder of its own: else each kind of build would compile everything anew.
    FLAGS="-Xswiftc -DTESTHOOKS --scratch-path .build/test-hooks"
    APP=GPeeksTest.app
elif [ "${1:-}" = "--release" ]; then
    RELEASE="${2:?--release needs a version, as 0.2.0}"
    BUILD="${3:?--release needs a build number}"
    if ! echo "$RELEASE" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
        echo "a version is three numbers, as 0.2.0, not $RELEASE" >&2
        exit 1
    fi
    # macOS 14 runs on Intel Macs too. Both architectures build into a folder of their own.
    FLAGS="--arch arm64 --arch x86_64"
fi

# shellcheck disable=SC2086
swift build -c release $FLAGS
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
# shellcheck disable=SC2086
cp "$(swift build -c release $FLAGS --show-bin-path)/GPeeks" "$APP/Contents/MacOS/GPeeks"
cp Info.plist "$APP/Contents/Info.plist"
if [ -n "$RELEASE" ]; then
    plutil -replace CFBundleShortVersionString -string "$RELEASE" "$APP/Contents/Info.plist"
    plutil -replace CFBundleVersion -string "$BUILD" "$APP/Contents/Info.plist"
fi
if [ "$APP" = GPeeksTest.app ]; then
    # Another app to the system: its own settings, and no file is opened with it by a double click.
    plutil -replace CFBundleIdentifier -string app.gpeeks.GPeeks.test "$APP/Contents/Info.plist"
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
if [ -n "$RELEASE" ]; then
    # What is published has its icon.
    if [ ! -f "$APP/Contents/Resources/Assets.car" ]; then
        echo "a release needs the app icon, and so full Xcode" >&2
        exit 1
    fi
    # The hardened runtime and a secure timestamp are what notarization asks for. The entitlement
    # lets GPeeks still send a route plan to Notes by Apple Events, which the runtime would block.
    codesign --force --options runtime --timestamp --entitlements GPeeks.entitlements \
        --sign "${SIGN_IDENTITY:-Developer ID Application}" "$APP"
    codesign --verify --strict --verbose=2 "$APP"
    echo "Built $APP $RELEASE ($BUILD) for $(lipo -archs "$APP/Contents/MacOS/GPeeks")"
    exit 0
fi
codesign --force --sign - "$APP"
echo "Built $APP"
