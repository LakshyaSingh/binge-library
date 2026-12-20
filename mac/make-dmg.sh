#!/bin/zsh
# Builds a universal (Apple silicon + Intel) Release copy of Binge Library, signs it ad hoc
# (no Apple developer certificate), and packages it as dist/Binge-Library.dmg.
#
# Keep that exact file name when uploading to a GitHub release: the website downloads
# releases/latest/download/Binge-Library.dmg, which always serves the newest release's copy.
#
# The app isn't notarized, so on first open people use System Settings ▸ Privacy & Security ▸
# Open Anyway. Ad-hoc signing keeps your developer certificate (and the email in its name) out
# of the downloaded app.
set -euo pipefail
cd "${0:A:h}"

if ! xcode-select -p | grep -q "Xcode.app"; then
  echo "Xcode isn't selected. Install Xcode, then run: sudo xcode-select -s /Applications/Xcode.app" >&2
  exit 1
fi

xcodegen generate >/dev/null
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" BingeLibrary/Info.plist)
DD=build.noindex/dmg
rm -rf "$DD/Build/Products/Release/Binge Library.app"

xcodebuild -project BingeLibrary.xcodeproj -scheme BingeLibrary -configuration Release \
  -derivedDataPath "$DD" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" \
  build -quiet

APP="$DD/Build/Products/Release/Binge Library.app"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"

# Everything the window shows: the app, a link to Applications, the background art and the
# disk's own icon. The dot-files are hidden in Finder.
STAGE=$(mktemp -d)
WORK=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
mkdir "$STAGE/.background"
swift scripts/make-dmg-background.swift "$WORK" >/dev/null
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" -out "$STAGE/.background/background.tiff" 2>/dev/null

# Lay out the window in a writable copy, then compress it.
VOL="Binge Library"
for v in "/Volumes/$VOL"*(N); do [ -d "$v" ] && hdiutil detach -quiet "$v" -force || true; done
RW="$WORK/rw.dmg"
hdiutil create -volname "$VOL" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW" >/dev/null
MNT=$(hdiutil attach -readwrite -noverify -noautoopen "$RW" | awk -F'\t' '/\/Volumes\//{print $NF}')

# Window: 660×420 of content, no toolbar, 128-point icons placed on the background's plates.
# Positions must match scripts/make-dmg-background.swift.
osascript <<OSA
tell application "Finder"
  tell disk "$(basename "$MNT")"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 860, 568}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 128
    set text size of opts to 13
    set label position of opts to bottom
    set background picture of opts to file ".background:background.tiff"
    set position of item "Binge Library.app" of container window to {170, 220}
    set position of item "Applications" of container window to {490, 220}
    update without registering applications
    delay 1
    close
    open
    delay 1
    close
  end tell
end tell
OSA
# The disk icon is the app's own icon, as Xcode compiled it into the app. Added after Finder
# has saved the layout, because Finder removes it while doing so.
if cp "$APP/Contents/Resources/AppIcon.icns" "$MNT/.VolumeIcon.icns" 2>/dev/null; then
  SetFile -a C "$MNT"
else
  echo "No AppIcon.icns; the disk keeps the default icon." >&2
fi
# Open this window by itself whenever the disk is mounted.
bless --folder "$MNT" --openfolder "$MNT" 2>/dev/null || true
sync
hdiutil detach -quiet "$MNT" || { sleep 2; hdiutil detach -quiet -force "$MNT"; }

mkdir -p ../dist
OUT="../dist/Binge-Library.dmg"
rm -f "$OUT"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -ov -o "$OUT" >/dev/null
rm -rf "$STAGE" "$WORK"

echo "Created ${OUT:A} (version $VERSION)"
shasum -a 256 "$OUT"
