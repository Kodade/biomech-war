# Publishing the website and docs

The release agent on the deployment Mac checks GitHub every five minutes while the user is logged in. After a stable desktop release goes public, the agent builds its website and player guide, deploys them together, then checks the live site. No Cloudflare credentials are stored in GitHub Actions.

If the Mac is asleep, offline or logged out, it catches up to the latest stable version when it runs again. Drafts, prereleases and older versions never trigger a deployment. Publishing several releases while the Mac is offline results in a single deployment of the latest one.

## Verify a release

From the matching checkout, run:

```bash
bash scripts/check_site.sh
curl -fsSL https://biomechwar.kodade.com/site-revision.txt
```

The revision file gives the current game tag and site source commit. For an automatic deployment this is the tagged commit. A separate docs refresh can have a newer commit for the same game version.

The agent checks the public revision, download page, hero image, loop and trailer links, video content types and seeking, docs, changelog, install instructions, multiplayer guide, search index, stylesheet, sitemap, redirect and room service. It records success locally only after all checks pass. A failed deployment is retried on the next scheduled run. The GitHub desktop release stays published.

The site build copies the WebP stills and two MP4s from `web/media/`. Keep each video below 25 MiB and test playback and seeking after changes. The silent `hero.mp4` loops while visible. Visitors who prefer reduced motion or data saving see the still until they press play. **Watch trailer** loads `gameplay.mp4` with sound and pauses the loop. Keep `web/.gdignore` in place so Godot skips the site assets.

## Prepare a release

1. Keep `APP_VERSION` in `scripts/game_config.gd` aligned with the tag. The top stable heading in both changelogs must use the form `## [1.2.3] - 2026-12-21`.
2. Update the player guide for changes to controls, menu labels, game modes and equipment. Keep historical test results tied to the release tested. The site build fills in current version labels and download filenames from the changelog.
3. Run `bash scripts/build_site.sh` and `python3 -B tests/test_site_release.py`. CI repeats the strict build and tests with a simulated future release.
4. Merge to main before tagging. Follow [Desktop builds and releases](../DESKTOP_APPS.md). The agent checks that the tag is part of main and that the game and changelog versions match it.

## Install or update the agent

Run on the deployment Mac from a clean, reviewed copy of main. Installation publishes the current docs from main for the latest stable version and registers the user LaunchAgent. It requires Python 3, Node, Wrangler, Git and uvx on the user's PATH, plus an existing Wrangler login for the account that owns `biomechwar-rooms`.

```bash
git switch main
git pull --ff-only
git status --short
bash scripts/install_site_agent.sh
```

The agent uses a separate Git cache and temporary builds. It does not switch branches or edit your working tree. It uses the macOS Wrangler login in `~/Library/Preferences/.wrangler` without copying credentials.

The website and the room directory share a Worker. The agent checks the tagged Worker, Wrangler configuration, MkDocs configuration and build scripts against the locally installed copies. If these change, review them and reinstall from main. This keeps a release from silently changing the room service, running new build code or switching deployment targets. Reinstall after changing the agent itself too.

## Refresh docs between releases

For a docs-only change, merge first. On the deployment Mac run:

```bash
agent="$HOME/Library/Application Support/BioMech War Docs/scripts/publish_site.py"
python3 -B "$agent" --main --dry-run
python3 -B "$agent" --main
```

This publishes the latest main only when its game version and changelog still match the public stable release. To test a tagged build without uploading, omit `--main` and keep `--dry-run`. Tags from before automation was installed may lack the required files.

## Troubleshooting and rollback

```bash
launchctl print "gui/$(id -u)/com.kodade.biomechwar.docs"
tail -60 "$HOME/Library/Logs/com.kodade.biomechwar.docs.log"
cat "$HOME/Library/Application Support/BioMech War Docs/deployed"
```

If authentication has expired, renew the Wrangler login on the deployment Mac. If a version check fails, compare the game version, the latest public release and the first dated stable changelog entry. To run the check immediately, use `launchctl kickstart "gui/$(id -u)/com.kodade.biomechwar.docs"`.

Before rolling back, disable the agent so it cannot republish the release. From the trusted checkout:

```bash
launchctl bootout "gui/$(id -u)/com.kodade.biomechwar.docs"
mv "$HOME/Library/LaunchAgents/com.kodade.biomechwar.docs.plist" "$HOME/Library/LaunchAgents/com.kodade.biomechwar.docs.plist.disabled"
cd relay-server
wrangler deployments list
wrangler rollback
```

Verify the prior site and room service. Review the fix, merge it and reinstall the agent to resume automatic deployment.
