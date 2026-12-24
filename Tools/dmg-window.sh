#!/bin/sh
# Makes Shared/Mac/dmg anew, the window of GPeeks.dmg: background.tiff, the picture behind the icons, and
# DS_Store, what the Finder writes down about a window (its size, the places of the icons, the picture).
# Run after the picture or the layout changed, on a Mac with a display: the Finder arranges the window
# of a throwaway disk image, which shows on the screen for a moment. Tools/dmg.sh only copies the two
# files, so a release arranges nothing.
#
# The picture is drawn by Tools/dmg-background.py; the places of the icons below and the places of the
# arrow and the boxes there belong together.
set -eu
cd "$(dirname "$0")/.."

if [ -e /Volumes/GPeeks ]; then
    echo "a volume GPeeks is mounted: eject it first" >&2
    exit 1
fi
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# The picture, once for each point and once for a Retina display, as one file.
python3 -I Tools/dmg-background.py 1 >"$TMP/background.svg"
python3 -I Tools/dmg-background.py 2 >"$TMP/background@2x.svg"
sips -s format png "$TMP/background.svg" --out "$TMP/background.png" >/dev/null
sips -s format png "$TMP/background@2x.svg" --out "$TMP/background@2x.png" >/dev/null
mkdir -p Shared/Mac/dmg
tiffutil -cathidpicheck "$TMP/background.png" "$TMP/background@2x.png" -out Shared/Mac/dmg/background.tiff

# A writable image with what a release image holds, by name: the Finder keeps a place by the name.
mkdir -p "$TMP/stage/.background" "$TMP/stage/GPeeks.app"
ln -s /Applications "$TMP/stage/Applications"
cp Shared/Mac/dmg/background.tiff "$TMP/stage/.background/background.tiff"
hdiutil create -volname GPeeks -srcfolder "$TMP/stage" -fs HFS+ -format UDRW -quiet "$TMP/window.dmg"
hdiutil attach "$TMP/window.dmg" -noautoopen -quiet

# 600 by 428: the picture is 600 by 400, and the title bar takes 28 points up to macOS 15 and 32 from
# macOS 26, where the last 4 points of the picture, which hold nothing, are cut off.
osascript <<'EOF'
with timeout of 60 seconds
	tell application "Finder"
		tell disk "GPeeks"
			open
			set current view of container window to icon view
			set toolbar visible of container window to false
			set statusbar visible of container window to false
			set pathbar visible of container window to false
			set the bounds of container window to {200, 160, 800, 588}
			set opts to the icon view options of container window
			set arrangement of opts to not arranged
			set icon size of opts to 128
			set text size of opts to 13
			set background picture of opts to file ".background:background.tiff"
			set position of item "GPeeks.app" of container window to {150, 185}
			set position of item "Applications" of container window to {450, 185}
			close
			open
			update without registering applications
			delay 2
			close
		end tell
	end tell
end timeout
EOF

# Ejected, the Finder has written everything down; mounted again, out of its sight, the file is read.
sync
hdiutil detach /Volumes/GPeeks -quiet
mkdir "$TMP/volume"
hdiutil attach "$TMP/window.dmg" -nobrowse -readonly -mountpoint "$TMP/volume" -quiet
cp "$TMP/volume/.DS_Store" Shared/Mac/dmg/DS_Store
hdiutil detach "$TMP/volume" -quiet
echo "Wrote Shared/Mac/dmg/background.tiff and Shared/Mac/dmg/DS_Store"
