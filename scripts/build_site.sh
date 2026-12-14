#!/usr/bin/env bash
# Builds the complete static site (landing page + brand assets + MkDocs /docs/)
# into relay-server/public/ ready for `wrangler deploy`.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="$ROOT_DIR/relay-server/public"

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/brand" "$OUT_DIR/fonts"

# 1. Landing page (HTML / CSS / JS)
APP_VERSION="$(awk -F'"' '/^const APP_VERSION: String = / {print $2}' "$ROOT_DIR/scripts/game_config.gd")"
if [[ ! "$APP_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+([+.-][a-zA-Z0-9_.-]+)?$ ]]; then
  echo "Missing or invalid APP_VERSION" >&2
  exit 1
fi
sed "s/data-release>Latest</data-release>v${APP_VERSION}</" "$ROOT_DIR/web/index.html" > "$OUT_DIR/index.html"
cp "$ROOT_DIR/web/styles.css" "$ROOT_DIR/web/app.js" "$OUT_DIR/"

# 2. Root web icons, manifest, and Open Graph image
cp "$ROOT_DIR/assets/brand/web/favicon.ico" \
   "$ROOT_DIR/assets/brand/web/favicon.svg" \
   "$ROOT_DIR/assets/brand/web/favicon-16x16.png" \
   "$ROOT_DIR/assets/brand/web/favicon-32x32.png" \
   "$ROOT_DIR/assets/brand/web/favicon-48x48.png" \
   "$ROOT_DIR/assets/brand/web/apple-touch-icon.png" \
   "$ROOT_DIR/assets/brand/web/android-chrome-192x192.png" \
   "$ROOT_DIR/assets/brand/web/android-chrome-512x512.png" \
   "$ROOT_DIR/assets/brand/web/maskable-512x512.png" \
   "$ROOT_DIR/assets/brand/web/site.webmanifest" \
   "$ROOT_DIR/assets/brand/social/og-image-1200x630.png" \
   "$OUT_DIR/"

# 3. SVG lockups and self-hosted woff2 fonts
cp "$ROOT_DIR/assets/brand/svg/logo-horizontal-dark.svg" \
   "$ROOT_DIR/assets/brand/svg/logo-stacked-dark.svg" \
   "$ROOT_DIR/assets/brand/svg/wordmark-dark.svg" \
   "$ROOT_DIR/assets/brand/svg/emblem.svg" \
   "$OUT_DIR/brand/"
cp "$ROOT_DIR/assets/fonts/"*.woff2 "$OUT_DIR/fonts/"

# 4. Stage the canonical changelog without overwriting the tracked docs mirror.
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp "$ROOT_DIR/mkdocs.yml" "$STAGE/"
cp -R "$ROOT_DIR/docs" "$STAGE/docs"
cp "$ROOT_DIR/CHANGELOG.md" "$STAGE/docs/CHANGELOG.md"

# 5. Build MkDocs into /docs/
if command -v uvx >/dev/null 2>&1; then
  (cd "$STAGE" && uvx --with mkdocs-material mkdocs build --strict -d "$OUT_DIR/docs")
else
  (cd "$STAGE" && mkdocs build --strict -d "$OUT_DIR/docs")
fi

echo "Built complete site into $OUT_DIR"
