#!/usr/bin/env bash
# Install from a reviewed checkout on the Mac that owns the Wrangler login.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/bin:$HOME/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
label=com.kodade.biomechwar.docs
domain="gui/$(id -u)"
app="$HOME/Library/Application Support/BioMech War Docs"
plist="$HOME/Library/LaunchAgents/$label.plist"
log="$HOME/Library/Logs/$label.log"
for tool in git node uvx wrangler python3; do command -v "$tool" >/dev/null; done
[[ -d "$HOME/Library/Preferences/.wrangler" ]] || { echo "Missing macOS Wrangler configuration" >&2; exit 1; }
mkdir -p "$app" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
# Seed from main so docs merged after the current game tag are included.
# Leave an existing job in place if preflight or publication fails.
python3 -B scripts/publish_site.py --main
if launchctl print "$domain/$label" >/dev/null 2>&1; then
  launchctl bootout "$domain/$label"
fi
git archive HEAD scripts/{publish_site.py,site_release.py,build_site.sh,check_site.sh} \
  relay-server/{worker.js,wrangler.toml} mkdocs.yml | tar -xf - -C "$app"

python3 - "$plist" "$label" "$app" "$log" <<'PY'
import os, plistlib, sys
path, label, app, log = sys.argv[1:]
with open(path, "wb") as out:
    plistlib.dump({
        "Label": label,
        "ProgramArguments": ["/usr/bin/env", "python3", "-B", "-u", app + "/scripts/publish_site.py"],
        "EnvironmentVariables": {"PATH": os.environ["PATH"], "GIT_TERMINAL_PROMPT": "0"},
        "WorkingDirectory": app,
        "RunAtLoad": True,
        "StartInterval": 300,
        "StandardOutPath": log,
        "StandardErrorPath": log,
    }, out)
PY
plutil -lint "$plist"
launchctl bootstrap "$domain" "$plist"
echo "Installed $label. Log: $log"
