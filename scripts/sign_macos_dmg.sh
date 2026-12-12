#!/usr/bin/env bash
# Signs BioMech War.app with your Apple Developer ID, packages a signed .dmg,
# optionally notarizes + staples it, and uploads it to the GitHub Release.
#
# Usage (run on your MacBook where your Developer ID keychain is unlocked):
#   ./scripts/sign_macos_dmg.sh v0.1.6
#   NOTARY_PROFILE=other-profile ./scripts/sign_macos_dmg.sh v0.1.6
#   NOTARY_PROFILE="" ./scripts/sign_macos_dmg.sh v0.1.6   # skip notarization
set -euo pipefail

TAG="${1:-v0.1.6}"
REPO="${GITHUB_REPO:-Kodade/biomech-war}"
IDENTITY="${APPLE_SIGN_IDENTITY:-Developer ID Application: Keith Bloemendaal (7J7BA9AK78)}"
NOTARY_PROFILE="${NOTARY_PROFILE-kodade-notarize}"
WORK_DIR="$(mktemp -d /tmp/biomech-sign.XXXXXX)"
trap 'rm -rf "$WORK_DIR"' EXIT

echo "==> Downloading BioMechWar-macOS.zip from $REPO ($TAG)..."
mkdir -p "$WORK_DIR/unzipped" "$WORK_DIR/dmg_root"
gh release download "$TAG" -R "$REPO" -p "BioMechWar-macOS.zip" -D "$WORK_DIR"
unzip -q "$WORK_DIR/BioMechWar-macOS.zip" -d "$WORK_DIR/unzipped"

APP_PATH="$(find "$WORK_DIR/unzipped" -maxdepth 2 -name "*.app" | head -n 1)"
if [ -z "$APP_PATH" ]; then
  echo "ERROR: Could not find .app bundle inside BioMechWar-macOS.zip" >&2
  exit 1
fi

cat > "$WORK_DIR/entitlements.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.security.cs.allow-jit</key>
  <true/>
  <key>com.apple.security.cs.allow-unsigned-executable-memory</key>
  <true/>
  <key>com.apple.security.cs.disable-library-validation</key>
  <true/>
</dict>
</plist>
PLIST

echo "==> Code-signing: $APP_PATH"
codesign --deep --force --options runtime --timestamp \
  --entitlements "$WORK_DIR/entitlements.plist" \
  --sign "$IDENTITY" "$APP_PATH"
codesign --verify --deep --strict --verbose=2 "$APP_PATH"

echo "==> Creating DMG..."
cp -R "$APP_PATH" "$WORK_DIR/dmg_root/BioMech War.app"
ln -s /Applications "$WORK_DIR/dmg_root/Applications"

OUT_DMG="$WORK_DIR/BioMechWar-${TAG}-macOS-signed.dmg"
hdiutil create -volname "BioMech War" -srcfolder "$WORK_DIR/dmg_root" -ov -format UDZO "$OUT_DMG"

echo "==> Signing DMG..."
codesign --force --timestamp --sign "$IDENTITY" "$OUT_DMG"
codesign --verify --verbose=2 "$OUT_DMG"

if [ -n "$NOTARY_PROFILE" ]; then
  echo "==> Submitting to Apple Notary Service (profile: $NOTARY_PROFILE)..."
  xcrun notarytool submit "$OUT_DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$OUT_DMG"
  spctl -a -vv -t open --context context:primary-signature "$OUT_DMG"
else
  echo "Note: Signed with Developer ID (skipping Apple notarization because NOTARY_PROFILE is empty)."
  echo "      Default Kodade profile is 'kodade-notarize' (stored via xcrun notarytool store-credentials)."
fi

echo "==> Uploading signed DMG to GitHub Release $TAG..."
gh release upload "$TAG" "$OUT_DMG" -R "$REPO" --clobber
echo "Done! Uploaded $(basename "$OUT_DMG") to https://github.com/$REPO/releases/tag/$TAG"
