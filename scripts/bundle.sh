#!/bin/zsh
# Builds the app plus its Notification Center widget extension and wraps them in build/VRMToolbar.app.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
APP=build/VRMToolbar.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/VRMToolbar" "$APP/Contents/MacOS/"
mkdir -p "$APP/Contents/Resources"; cp Resources/AppIcon.icns "$APP/Contents/Resources/"
BIN="$(swift build -c release --show-bin-path)"
VERSION=0.6.0
# Sparkle (updates). Its XPC services are only needed by sandboxed apps.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
mkdir -p "$APP/Contents/Frameworks"
ditto .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework "$SPARKLE"
rm -rf "$SPARKLE/XPCServices" "$SPARKLE/Versions/B/XPCServices"
APPEX="$APP/Contents/PlugIns/VRMWidget.appex"
mkdir -p "$APPEX/Contents/MacOS"
cp "$BIN/VRMWidget" "$APPEX/Contents/MacOS/"
# App Intents metadata makes the widgets configurable ("Edit Widget"). Xcode normally generates it; SwiftPM doesn't,
# so run the processor on the constant values the Swift compiler already extracted.
OBJ="$(find .build/out/Intermediates.noindex -path '*Release/VRMWidget-p.build/Objects-normal/arm64' -type d | head -1)"
META="$(mktemp -d)"
ls "$PWD"/Sources/VRMWidget/*.swift > "$META/sources.list"
ls "$PWD/$OBJ"/*.swiftconstvalues > "$META/const.list"
mkdir -p "$APPEX/Contents/Resources"
xcrun appintentsmetadataprocessor --output "$APPEX/Contents/Resources" \
  --toolchain-dir "$(dirname "$(dirname "$(dirname "$(xcrun --find swiftc)")")")" --module-name VRMWidget \
  --sdk-root "$(xcrun --show-sdk-path)" --xcode-version "$(xcodebuild -version | awk '/Build/{print $3}')" \
  --platform-family macOS --deployment-target 14.0 --target-triple arm64-apple-macos14.0 \
  --source-file-list "$META/sources.list" --swift-const-vals-list "$META/const.list" >/dev/null 2>&1
rm -rf "$META"
cat > "$APPEX/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>VRMWidget</string>
<key>CFBundleIdentifier</key><string>world.walther.vrm-toolbar.widget</string>
<key>CFBundleName</key><string>VRM Toolbar Widgets</string>
<key>CFBundleDisplayName</key><string>VRM Toolbar</string>
<key>CFBundlePackageType</key><string>XPC!</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSExtension</key><dict><key>NSExtensionPointIdentifier</key><string>com.apple.widgetkit-extension</string></dict>
</dict></plist>
PLIST
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>VRMToolbar</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleIdentifier</key><string>world.walther.vrm-toolbar</string>
<key>CFBundleName</key><string>VRM Toolbar</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSSupportsLiveActivities</key><true/>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>SUFeedURL</key><string>https://svenwal.github.io/VRM-Toolbar/appcast.xml</string>
<key>SUPublicEDKey</key><string>HiXV7rC/K2vKxNn6x4eueZXNc47xX1niMrtEYWyEbLA=</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
# A stable signing identity keeps the Keychain from asking for your password after every rebuild.
# Override with SIGN_IDENTITY=...; falls back to ad-hoc (which changes identity on each build).
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development:[^"]*\)".*/\1/p' | head -1)}"
# Distribution builds (scripts/release.sh) need the hardened runtime and a secure timestamp for notarization.
SIGN_FLAGS=()
[[ "$IDENTITY" == "Developer ID"* ]] && SIGN_FLAGS=(--options runtime --timestamp)
if [[ -n "$IDENTITY" ]]; then
  # Inside out: Sparkle's helpers, then the framework, then our bundles.
  for part in "$SPARKLE/Versions/B/Autoupdate" "$SPARKLE/Versions/B/Updater.app" "$SPARKLE"; do
    codesign --force $SIGN_FLAGS --sign "$IDENTITY" "$part"
  done
  codesign --force $SIGN_FLAGS --sign "$IDENTITY" --identifier world.walther.vrm-toolbar.widget --entitlements Resources/Widget.entitlements "$APPEX"
  codesign --force $SIGN_FLAGS --sign "$IDENTITY" --identifier world.walther.vrm-toolbar --entitlements Resources/App.entitlements "$APP"
else
  echo "warning: no signing identity found, using ad-hoc signature (Keychain will prompt after each rebuild)"
  for part in "$SPARKLE/Versions/B/Autoupdate" "$SPARKLE/Versions/B/Updater.app" "$SPARKLE"; do
    codesign --force --sign - "$part"
  done
  codesign --force --sign - --entitlements Resources/Widget.entitlements "$APPEX"
  codesign --force --sign - "$APP"
fi
echo "Built $APP"
