#!/bin/sh
# Sends GPeeks.app or GPeeks.dmg to Apple's notary service, waits for the answer and staples the ticket to
# it, so that it opens on a Mac without asking Apple first. Apple's answer can take minutes.
#
# Tools/notarize.sh GPeeks.app   the app as Tools/build.sh --release built it
# Tools/notarize.sh GPeeks.dmg   the disk image as Tools/dmg.sh packed it
#
# Needs APPLE_ID, APPLE_TEAM_ID and APPLE_APP_PASSWORD (an app-specific password), from the environment or
# from Sources/GPeeks/.env.local, which git ignores.
set -eu
cd "$(dirname "$0")/.."

FILE="${1:?notarize.sh needs GPeeks.app or GPeeks.dmg}"
if [ -f Sources/GPeeks/.env.local ]; then
    set -a
    # shellcheck source=/dev/null
    . Sources/GPeeks/.env.local
    set +a
fi
: "${APPLE_ID:?APPLE_ID is not set}"
: "${APPLE_TEAM_ID:?APPLE_TEAM_ID is not set}"
: "${APPLE_APP_PASSWORD:?APPLE_APP_PASSWORD is not set}"

case "$FILE" in
    *.app)
        # The service takes no folder: the app goes up as a zip, and the ticket into the app itself.
        TMP=$(mktemp -d)
        trap 'rm -rf "$TMP"' EXIT
        UPLOAD="$TMP/GPeeks.zip"
        ditto -c -k --keepParent "$FILE" "$UPLOAD"
        ;;
    *.dmg) UPLOAD="$FILE" ;;
    *)
        echo "notarize.sh takes an .app or a .dmg, not $FILE" >&2
        exit 1
        ;;
esac

RESULT=$(xcrun notarytool submit "$UPLOAD" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
    --password "$APPLE_APP_PASSWORD" --wait --output-format json)
echo "$RESULT"
ID=$(echo "$RESULT" | plutil -extract id raw -o - -)
STATUS=$(echo "$RESULT" | plutil -extract status raw -o - -)
if [ "$STATUS" != Accepted ]; then
    # Apple's log says which file and which rule.
    xcrun notarytool log "$ID" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_PASSWORD"
    exit 1
fi
xcrun stapler staple "$FILE"
# What Gatekeeper will say on the Mac of somebody who downloaded it.
case "$FILE" in
    *.app) spctl --assess --type execute --verbose=2 "$FILE" ;;
    *.dmg) spctl --assess --type open --context context:primary-signature --verbose=2 "$FILE" ;;
esac
echo "Notarized: $FILE"
