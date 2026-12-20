#!/bin/sh
# Sends GPeeks.app, as Tools/build.sh --release built it, to Apple's notary service, waits for the answer,
# staples the ticket to the app and packs it as GPeeks.zip, the file of a release. Apple's answer can
# take minutes. Needs APPLE_ID, APPLE_TEAM_ID and APPLE_APP_PASSWORD (an app-specific password).
set -eu
cd "$(dirname "$0")/.."

: "${APPLE_ID:?APPLE_ID is not set}"
: "${APPLE_TEAM_ID:?APPLE_TEAM_ID is not set}"
: "${APPLE_APP_PASSWORD:?APPLE_APP_PASSWORD is not set}"

APP=GPeeks.app
ZIP=GPeeks.zip
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
RESULT=$(xcrun notarytool submit "$ZIP" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
    --password "$APPLE_APP_PASSWORD" --wait --output-format json)
echo "$RESULT"
ID=$(echo "$RESULT" | plutil -extract id raw -o - -)
STATUS=$(echo "$RESULT" | plutil -extract status raw -o - -)
if [ "$STATUS" != Accepted ]; then
    # Apple's log says which file and which rule.
    xcrun notarytool log "$ID" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_PASSWORD"
    exit 1
fi
# The ticket goes into the app, so that it opens without asking Apple first; the zip is packed anew with it.
xcrun stapler staple "$APP"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
spctl --assess --type execute --verbose=2 "$APP"
echo "Notarized: $ZIP"
