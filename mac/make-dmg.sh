#!/bin/zsh
# Builds a universal (Apple silicon + Intel) Release copy of Binge Library, signs it ad hoc
# (no Apple developer certificate), and packages it as dist/Binge-Library.dmg. Also writes
# dist/appcast.xml, the signed feed that tells installed copies about this version.
#
# Every GitHub release needs both files, under those exact names: the website downloads
# releases/latest/download/Binge-Library.dmg and the app reads releases/latest/download/appcast.xml.
#
# Before running it: raise both version numbers in project.yml (the app compares CFBundleVersion)
# and write what's new in release-notes/<version>.md.
#
# Updates are signed with a private key in the login Keychain (account "binge-library"). Without it,
# installed copies can never be updated again, so keep a backup. To use a key file instead of the
# Keychain, set SPARKLE_KEY_FILE to its path.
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
NOTES="release-notes/$VERSION.md"
if [ -z "$(/usr/libexec/PlistBuddy -c "Print SUPublicEDKey" BingeLibrary/Info.plist)" ]; then
  echo "SUPublicEDKey in project.yml is empty, so this copy could never update itself. Create the key" >&2
  echo "with Sparkle's generate_keys --account binge-library, and paste the public key there." >&2
  exit 1
fi
[ -f "$NOTES" ] || { echo "Write what's new in mac/$NOTES first." >&2; exit 1; }
rm -rf "$DD/Build/Products/Release/Binge Library.app"

xcodebuild -project BingeLibrary.xcodeproj -scheme BingeLibrary -configuration Release \
  -derivedDataPath "$DD" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" \
  build -quiet

APP="$DD/Build/Products/Release/Binge Library.app"
# Sign again without Xcode's debugging entitlement. Sparkle inside keeps its own signatures.
codesign --force --sign - "$APP/Contents/MacOS/binge-mcp"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"

# Everything the window shows: the app, a link to Applications, the background art and the
# disk's own icon. The dot-files are hidden in Finder.
STAGE=$(mktemp -d)
WORK=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
mkdir "$STAGE/.background"
swiftc BingeLibrary/Views/CinemaArt.swift scripts/make-dmg-background.swift -o "$WORK/draw-background"
"$WORK/draw-background" "$WORK" >/dev/null
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" -out "$STAGE/.background/background.tiff" 2>/dev/null

# Lay out the window in a writable copy, then compress it.
VOL="Binge Library"
for v in "/Volumes/$VOL"*(N); do [ -d "$v" ] && hdiutil detach -quiet "$v" -force || true; done
RW="$WORK/rw.dmg"
hdiutil create -volname "$VOL" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW" >/dev/null
MNT=$(hdiutil attach -readwrite -noverify -noautoopen "$RW" | awk -F'\t' '/\/Volumes\//{print $NF}')

# Window: 720×480 of content, no toolbar, 128-point icons placed on the background's cinema screen.
# Positions must match scripts/make-dmg-background.swift.
osascript <<OSA
tell application "Finder"
  tell disk "$(basename "$MNT")"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 920, 628}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 128
    set text size of opts to 13
    set label position of opts to bottom
    set background picture of opts to file ".background:background.tiff"
    set position of item "Binge Library.app" of container window to {216, 206}
    set position of item "Applications" of container window to {504, 206}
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

# The update feed: this version only, signed, with the release notes inside.
FEED=$(mktemp -d)
cp "$OUT" "$FEED/"
cp "$NOTES" "$FEED/Binge-Library.md"
if [ -n "${SPARKLE_KEY_FILE:-}" ]; then KEY=(--ed-key-file "$SPARKLE_KEY_FILE"); else KEY=(--account binge-library); fi
"$DD/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast" "${KEY[@]}" --embed-release-notes --maximum-deltas 0 \
  --download-url-prefix "https://github.com/LakshyaSingh/binge-library/releases/download/v$VERSION/" "$FEED"
grep -q 'sparkle:edSignature=' "$FEED/appcast.xml" && grep -q 'sparkle-signatures:' "$FEED/appcast.xml" \
  || { echo "The update feed isn't signed. Don't publish it." >&2; exit 1; }
mv "$FEED/appcast.xml" ../dist/appcast.xml
rm -rf "$FEED"

echo "Created ${OUT:A} and appcast.xml (version $VERSION)"
echo "Publish: gh release create v$VERSION dist/Binge-Library.dmg dist/appcast.xml --title 'Binge Library $VERSION' --notes-file mac/$NOTES"
shasum -a 256 "$OUT"
