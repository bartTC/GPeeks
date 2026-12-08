#!/bin/sh
# Builds GPeeks.app in this directory. Needs only the Xcode command line tools.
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
codesign --force --sign - "$APP"
echo "Built $APP"
