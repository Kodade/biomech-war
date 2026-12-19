#!/usr/bin/env bash
# Execute the workflow's actual shell steps with local assets and a fake GitHub CLI.
set -euo pipefail
cd "$(dirname "$0")/.."
export RUNNER_TEMP
RUNNER_TEMP="$(mktemp -d)"
trap 'rm -rf "$RUNNER_TEMP"' EXIT

step() {
  awk -v name="$1" '
    index($0, "      - name: " name) == 1 { found=1 }
    found && /^        run: \|/ { body=1; next }
    body && /^ *[^ ]/ && !/^          / { exit }
    body { sub(/^          /, ""); print }
    END { if (!body) exit 1 }
  ' .github/workflows/release-desktop.yml > "$RUNNER_TEMP/$2"
}
step "Validate tag" resolve
step "Stamp release" stamp
step "Create or update draft" create
step "Verify signed assets" verify
cp CHANGELOG.md export_presets.cfg "$RUNNER_TEMP"
cd "$RUNNER_TEMP"
mkdir dist
touch dist/BioMechWar-Linux.tar.gz
(cd dist && sha256sum BioMechWar-Linux.tar.gz > checksums.sha256)
export MACOS_SHA WINDOWS_SHA MACOS_SIGNED=true WINDOWS_SIGNED=true
MACOS_SHA="$(cut -d' ' -f1 dist/checksums.sha256)"
WINDOWS_SHA="$MACOS_SHA"
export TARGET_SHA=0123456789012345678901234567890123456789 GITHUB_REPOSITORY=offline/test
export GITHUB_SHA="$TARGET_SHA" GITHUB_OUTPUT="$PWD/outputs"
export PATH="$PWD:/usr/bin:/bin"

cat > gh <<'MOCK'
#!/usr/bin/env bash
set -eu
echo "$*" >> calls
case "$1 $2" in
  "api "*) echo "$TARGET_SHA" ;;
  "release view") [[ -f state.json ]] && jq -r "${!#}" state.json ;;
  "release create")
    [[ "$*" == *" --draft "* && "$*" == *" --verify-tag "* ]]
    echo "{\"isDraft\":true,\"isPrerelease\":${7#--prerelease=}}" > state.json ;;
  "release edit")
    if [[ "$*" == *" --prerelease" ]]; then
      jq '.isPrerelease=true' state.json > tmp && mv tmp state.json
    else
      [[ "$*" == *" --draft=false --latest" ]]
    fi ;;
  "release upload") [[ "$4" == dist/BioMechWar-Linux.tar.gz ]] ;;
  "release download")
    mkdir draft
    touch "draft/BioMechWar-$TAG-macOS-signed.dmg" draft/BioMechWar-{Windows.zip,Linux.tar.gz}
    jq --args '.assets=($ARGS.positional | map({name: .}))' "BioMechWar-$TAG-macOS-signed.dmg" BioMechWar-{Windows.zip,Linux.tar.gz} < state.json > tmp
    mv tmp state.json ;;
  *) exit 1 ;;
esac
MOCK
chmod +x gh

run_case() {
  export TAG="$1" GITHUB_EVENT_NAME="$2"
  rm -f state.json calls
  rm -rf draft
  if [[ "$2" == workflow_dispatch ]]; then
    echo '{"isDraft":true,"isPrerelease":false}' > state.json
  fi
  bash -e resolve
  bash -e stamp
  grep -qx 'application/version="0.5.0"' export_presets.cfg
  grep -qx 'application/file_version="0.5.0.0"' export_presets.cfg
  bash -e create
  bash -e verify
  if [[ "$TAG" == v0.5.0 ]]; then
    grep -q -- '--draft=false --latest' calls
    if grep -q 'playtest build' release-notes.md; then exit 1; fi
  else
    jq -e '.isDraft and .isPrerelease' state.json
    if grep -Eq -- '--draft=false|--latest|release publish' calls; then exit 1; fi
    if [[ "$TAG" == v0.5.0-rc.1 ]]; then grep -q 'playtest build' release-notes.md; fi
  fi
  echo "PASS $TAG $2"
}
for event in push workflow_dispatch; do
  run_case v0.5.0 "$event"
  run_case v0.5.0.1 "$event"
  run_case v0.5.0-rc.1 "$event"
done

for state in '{"isDraft":true,"isPrerelease":false}' '{"isDraft":false,"isPrerelease":true}'; do
  echo "$state" > state.json
  rm -rf draft
  if bash -e verify > rejected.log; then exit 1; fi
  grep -Eq "Expected a draft (prerelease|containing exactly)" rejected.log
  if grep -Eq -- '--draft=false|--latest' calls; then exit 1; fi
  echo "PASS rejected $state"
done
