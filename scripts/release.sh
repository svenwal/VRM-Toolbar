#!/bin/zsh
# Builds a Developer ID signed, notarized DMG → build/VRMToolbar-<version>.dmg
# One-time setup: xcrun notarytool store-credentials vrm-notary --team-id <TEAMID>
set -euo pipefail
cd "$(dirname "$0")/.."
PROFILE="${NOTARY_PROFILE:-vrm-notary}"
export SIGN_IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1)}"
[[ -n "$SIGN_IDENTITY" ]] || { echo "No Developer ID Application identity found" >&2; exit 1; }
./scripts/bundle.sh
APP=build/VRMToolbar.app
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DMG="build/VRMToolbar-$VERSION.dmg"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"; ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "VRM Toolbar" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"
codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait | tee build/notary.log
grep -q "status: Accepted" build/notary.log || { echo "Notarization failed, see: xcrun notarytool log <id> --keychain-profile $PROFILE" >&2; exit 1; }
xcrun stapler staple "$DMG"
spctl -a -t open --context context:primary-signature -v "$DMG"
echo "Built $DMG"
# The StableBar widget package, attached to the release next to the DMG.
ZIP=build/VRM-Toolbar-StableBar.zip
rm -f "$ZIP"
ditto -c -k --norsrc --keepParent stablebar/vrm-toolbar "$ZIP"
echo "Built $ZIP"
# The Sparkle appcast, signed with the EdDSA key in the login keychain and served from docs/.
# Publish the GitHub release first, then push docs/appcast.xml, so the feed never points at a missing DMG.
FEED="$(mktemp -d)"
cp "$DMG" "$FEED/"
.build/artifacts/sparkle/Sparkle/bin/generate_appcast \
  --download-url-prefix "https://github.com/svenwal/VRM-Toolbar/releases/download/v$VERSION/" \
  --link "https://svenwal.github.io/VRM-Toolbar/" \
  -o docs/appcast.xml "$FEED"
rm -rf "$FEED"
echo "Wrote docs/appcast.xml"
