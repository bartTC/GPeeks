#!/bin/sh
# Packs GPeeks.app, as Tools/build.sh --release built it, into GPeeks.dmg, the file of a release: a disk
# image with the app beside a link to the Applications folder, to drag the one onto the other. Signed with
# the Developer ID of the keychain (or SIGN_IDENTITY), ready for Tools/notarize.sh.
#
# The window of the image is that of Shared/Mac/dmg: background.tiff is the picture behind the icons, and
# DS_Store is what the Finder wrote down about a window arranged once (its size, the places of the two
# icons, the picture). Both are copied in; nothing is arranged at the build.
#
# The app is notarized before it is packed, so that the copy in the image has its ticket.
set -eu
cd "$(dirname "$0")/.."

APP=GPeeks.app
DMG=GPeeks.dmg
if ! codesign --display --verbose=2 "$APP" 2>&1 | grep -q '^Authority=Developer ID Application'; then
    echo "$APP is not signed with a Developer ID: just release-build first" >&2
    exit 1
fi

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/$APP"
ln -s /Applications "$STAGE/Applications"
mkdir "$STAGE/.background"
cp Shared/Mac/dmg/background.tiff "$STAGE/.background/background.tiff"
cp Shared/Mac/dmg/DS_Store "$STAGE/.DS_Store"

# hdiutil at times finds the folder busy, on a Mac at GitHub above all: Spotlight or the like has a file
# open. A second try a moment later goes through.
TRY=1
until hdiutil create -volname GPeeks -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov -quiet "$DMG"; do
    if [ "$TRY" -ge 3 ]; then
        echo "hdiutil made no $DMG in $TRY tries" >&2
        exit 1
    fi
    TRY=$((TRY + 1))
    sleep 5
done
codesign --force --timestamp --sign "${SIGN_IDENTITY:-Developer ID Application}" "$DMG"
codesign --verify --verbose=2 "$DMG"
echo "Packed $DMG ($(du -h "$DMG" | cut -f1 | tr -d ' '))"
