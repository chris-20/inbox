#!/bin/bash
# Packs build/Inbox.app into build/Inbox.dmg: a light window with Inbox on the left,
# Applications on the right and a mail flying once from one to the other (scripts/dmg/background.png).
#   scripts/dmg.sh            after ./build.sh
# Finder lays the window out, so the first run asks to let Terminal control Finder.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/Inbox.app
DMG=build/Inbox.dmg
[ -d "$APP" ] || { echo "No $APP: run ./build.sh first." >&2; exit 1; }
VOLNAME="Inbox $(cat VERSION)"

STAGE=$(mktemp -d)
RW="$(mktemp -d)/Inbox-rw.dmg"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
mkdir "$STAGE/.background"
cp scripts/dmg/background.png "$STAGE/.background/"
hdiutil create -volname "$VOLNAME" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW" >/dev/null
rm -rf "$STAGE"

# Mounted where Finder sees it; a second "Inbox x.y.z" would mount as "… 1", so take the real name.
MOUNT=$(hdiutil attach -readwrite -noverify -noautoopen "$RW" | awk -F'\t' '/\/Volumes\// { print $NF; exit }')
DISK=$(basename "$MOUNT")
trap 'hdiutil detach -quiet "$MOUNT" 2>/dev/null || true' EXIT

# Icon centres and window size match scripts/dmg/background.py (660x420 pt).
osascript <<OSA
tell application "Finder"
  tell disk "$DISK"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 120, 860, 568}
    set opts to icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 128
    set text size of opts to 13
    set background picture of opts to file ".background:background.png"
    set position of item "Inbox.app" of container window to {165, 190}
    set position of item "Applications" of container window to {495, 190}
    update without registering applications
    delay 1
    close
  end tell
end tell
OSA

# The app's icon for the disk itself: in the window's title bar, on the desktop, in the sidebar.
# After Finder's layout, which otherwise drops it again.
cp "$APP/Contents/Resources/Inbox.icns" "$MOUNT/.VolumeIcon.icns"
SetFile -a C "$MOUNT"

sync
hdiutil detach -quiet "$MOUNT"
trap - EXIT
rm -f "$DMG"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null
rm -f "$RW"
echo "Built $DMG ($VOLNAME)"
