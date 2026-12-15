#!/usr/bin/env bash
# CI and manual recovery both sign the same verified Actions artifact.
set -euo pipefail

TAG="${1:?Usage: sign_macos_dmg.sh TAG ARTIFACT_DIRECTORY MANIFEST_SHA256}"
DIST="${2:?Missing artifact directory}"
MANIFEST_SHA="${3:?Missing checksum manifest digest from the export job}"
[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+([-.][0-9A-Za-z.]+)?$ && "$MANIFEST_SHA" =~ ^[0-9a-f]{64}$ ]] || exit 1
REPO="${GITHUB_REPOSITORY:-${GITHUB_REPO:-Kodade/biomech-war}}"
IDENTITY="${APPLE_SIGN_IDENTITY:-Developer ID Application: Keith Bloemendaal (7J7BA9AK78)}"
WORK_DIR="$(mktemp -d /tmp/biomech-sign.XXXXXX)"
trap 'rm -rf "$WORK_DIR"' EXIT

(
  cd "$DIST"
  echo "$MANIFEST_SHA  checksums.sha256" | shasum -a 256 --check
  shasum -a 256 --check checksums.sha256
)
mkdir -p "$WORK_DIR/unzipped" "$WORK_DIR/dmg_root"
unzip -q "$DIST/BioMechWar-macOS.zip" -d "$WORK_DIR/unzipped"
apps=("$WORK_DIR/unzipped"/*.app)
[[ ${#apps[@]} == 1 ]] || exit 1
APP_PATH="${apps[0]}"
sha="$(gh api "repos/$REPO/commits/refs/tags/$TAG" --jq .sha)"
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || exit 1
grep -Fx "BioMech War source: https://github.com/Kodade/biomech-war/tree/$sha" "$APP_PATH/Contents/Resources/LICENSES/SOURCE.txt"

notarize() {
  local auth=(--keychain-profile "${NOTARY_PROFILE:-kodade-notarize}")
  if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
    auth=(--apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_NOTARY_PASSWORD")
  fi
  xcrun notarytool submit "$1" "${auth[@]}" --wait
  xcrun stapler staple "$2"
  xcrun stapler validate "$2"
}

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

ditto -c -k --keepParent "$APP_PATH" "$WORK_DIR/app.zip"
notarize "$WORK_DIR/app.zip" "$APP_PATH"
spctl -a -vv -t execute "$APP_PATH"

echo "==> Creating DMG..."
cp -R "$APP_PATH" "$WORK_DIR/dmg_root/BioMech War.app"
ln -s /Applications "$WORK_DIR/dmg_root/Applications"

OUT_DMG="$WORK_DIR/BioMechWar-${TAG}-macOS-signed.dmg"
hdiutil create -volname "BioMech War" -srcfolder "$WORK_DIR/dmg_root" -ov -format UDZO "$OUT_DMG"

echo "==> Signing DMG..."
codesign --force --timestamp --sign "$IDENTITY" "$OUT_DMG"
codesign --verify --verbose=2 "$OUT_DMG"

notarize "$OUT_DMG" "$OUT_DMG"
spctl -a -vv -t open --context context:primary-signature "$OUT_DMG"

if [[ "$(gh release view "$TAG" -R "$REPO" --json isDraft --jq .isDraft)" != true ]]; then
  echo "Refusing to update a published release." >&2
  exit 1
fi
gh release upload "$TAG" "$OUT_DMG" -R "$REPO" --clobber
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "asset_sha=$(shasum -a 256 "$OUT_DMG" | cut -d' ' -f1)" >> "$GITHUB_OUTPUT"
fi
shasum -a 256 "$OUT_DMG"
