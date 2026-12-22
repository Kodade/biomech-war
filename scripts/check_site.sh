#!/usr/bin/env bash
# Checks a deployed BioMech War site: landing page, docs, release notes and the
# room-code service. Read-only. Usage: scripts/check_site.sh [base-url] [version]
# Defaults: https://biomechwar.kodade.com and the version in scripts/game_config.gd.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE="${1:-https://biomechwar.kodade.com}"
BASE="${BASE%/}"
VERSION="${2:-$(sed -n 's/^const APP_VERSION: String = "\(.*\)"/\1/p' "$ROOT_DIR/scripts/game_config.gd")}"
FAILED=0

# Prints PASS/FAIL for one URL; an optional third argument must appear in the body.
check() {
  local label="$1" path="$2" needle="${3:-}" body status
  body="$(mktemp)"
  status="$(curl -sS -L --max-time 15 -o "$body" -w '%{http_code}' "$BASE$path" || echo 000)"
  if [[ "$status" != "200" ]]; then
    echo "FAIL  $label  $path  HTTP $status"
    FAILED=1
  elif [[ -n "$needle" ]] && ! LC_ALL=C grep -aqF -- "$needle" "$body"; then
    echo "FAIL  $label  $path  missing: $needle"
    FAILED=1
  else
    echo "PASS  $label  $path"
  fi
  rm -f "$body"
}

check "Landing page" "/" "v$VERSION release notes"
check "Gameplay trailer link" "/" 'href="media/gameplay.mp4"'
check "Hero image" "/media/enforcer.webp" "WEBP"
check "Silent gameplay loop" "/" 'data-src="media/hero.mp4"'
for path in /media/hero.mp4 /media/gameplay.mp4; do
  # Check the media type and a player's initial byte probe without fetching both movies.
  media="$(curl -sSLI --max-time 15 -o /dev/null -w '%{http_code} %{content_type}' "$BASE$path" || true)"
  if [[ "$media" == "200 video/mp4"* ]]; then
    echo "PASS  Video type  $path"
  else
    echo "FAIL  Video type  $path  got: $media"
    FAILED=1
  fi
  range_status="$(curl -sSL --max-time 15 --range 0-1 -o /dev/null -w '%{http_code} %{size_download}' "$BASE$path" || true)"
  if [[ "$range_status" == "206 2" ]]; then
    echo "PASS  Video seeking  $path"
  else
    echo "FAIL  Video seeking  $path  got: $range_status"
    FAILED=1
  fi
done
if [[ -n "${SITE_COMMIT:-}" ]]; then
  check "Site revision" "/site-revision.txt" "$SITE_COMMIT"
fi
check "Room service health" "/health" '"ok":true'
check "Public room list" "/rooms" ""
check "Docs home" "/docs/" "Current release: <a href=\"CHANGELOG/\">v$VERSION</a>"
check "Changelog" "/docs/CHANGELOG/" "[$VERSION] - "
check "Install guide" "/docs/guide/install/" "BioMechWar-v$VERSION-macOS-signed.dmg"
check "First match" "/docs/guide/first-match/" "PRACTICE / SECTOR 7"
check "Multiplayer guide" "/docs/PLAYING_MULTIPLAYER/" "id=\"host-and-join\""
check "Desktop builds" "/docs/DESKTOP_APPS/" "id=\"manual-macos-recovery\""
check "Search index" "/docs/search/search_index.json" "guide/controls/"
check "Docs stylesheet" "/docs/assets/brand.css" "--md-default-bg-color"
check "Sitemap" "/docs/sitemap.xml" "guide/troubleshooting/"

# /docs without a slash must redirect to /docs/.
redirect="$(curl -sS --max-time 15 -o /dev/null -w '%{http_code} %{redirect_url}' "$BASE/docs" || true)"
if [[ "$redirect" == "301 $BASE/docs/" ]]; then
  echo "PASS  Docs redirect  /docs"
else
  echo "FAIL  Docs redirect  /docs  got: $redirect"
  FAILED=1
fi

if [[ "$FAILED" -ne 0 ]]; then
  echo "Site check failed for $BASE (v$VERSION)"
  exit 1
fi
echo "Site check passed for $BASE (v$VERSION)"
