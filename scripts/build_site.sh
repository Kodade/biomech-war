#!/usr/bin/env bash
# Builds the complete static site (landing page + brand assets + MkDocs /docs/)
# into relay-server/public/ ready for `wrangler deploy`.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="$ROOT_DIR/relay-server/public"

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/brand" "$OUT_DIR/fonts" "$OUT_DIR/media"

# 1. Landing page, gameplay stills, silent loop and on-demand trailer
cp "$ROOT_DIR/web/styles.css" "$ROOT_DIR/web/app.js" "$OUT_DIR/"
cp "$ROOT_DIR/web/media/"*.webp "$OUT_DIR/media/"
# The assets binding can omit Content-Length. Supply the total for byte ranges.
for video in hero.mp4 gameplay.mp4; do
  cp "$ROOT_DIR/web/media/$video" "$OUT_DIR/media/"
  bytes="$(wc -c < "$OUT_DIR/media/$video")"
  printf '/media/%s\n  X-Video-Bytes: %d\n' "$video" "$bytes"
done > "$OUT_DIR/_headers"
TAG="$(python3 "$ROOT_DIR/scripts/site_release.py")"
sed "s/{{ release_tag }}/$TAG/g" "$ROOT_DIR/web/index.html" > "$OUT_DIR/index.html"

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
mkdir "$STAGE/scripts"
cp "$ROOT_DIR/scripts/site_release.py" "$STAGE/scripts/"
cp -R "$ROOT_DIR/docs" "$STAGE/docs"
cp "$ROOT_DIR/CHANGELOG.md" "$STAGE/docs/CHANGELOG.md"

# 5. Build MkDocs into /docs/
if command -v uvx >/dev/null 2>&1; then
  (cd "$STAGE" && uvx --with 'mkdocs-material>=9.5,<10' mkdocs@1.6.1 build --strict -d "$OUT_DIR/docs")
else
  (cd "$STAGE" && mkdocs build --strict -d "$OUT_DIR/docs")
fi

echo "Built complete site into $OUT_DIR"
