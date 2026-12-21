# Publishing the website and docs

`biomechwar.kodade.com` is one Cloudflare Worker, `biomechwar-rooms`, defined in `relay-server/wrangler.toml`. It serves:

- the room-code directory: `/health`, `/rooms` and `/rooms/*`, backed by the `ROOMS` KV namespace;
- static assets from `relay-server/public/`: the landing page, brand files and this MkDocs site under `/docs/`.

`relay-server/public/` is generated and not tracked. A deploy uploads the Worker code from your checkout together with the generated assets. KV data, the custom domain and room codes are unaffected.

Publishing a GitHub release does **not** update the website. Run these steps after every release, and after any docs change merges, so the site and the latest release stay in step.

## Requirements

- A clean, current `main` checkout.
- Bash, `curl`, Node.js 18 or later and either `uvx` (from uv) or `mkdocs` with `mkdocs-material`.
- Wrangler authenticated to the Kodade Cloudflare account: run `npx wrangler login` once in an interactive terminal, or export a `CLOUDFLARE_API_TOKEN` that can edit Workers scripts and routes for `kodade.com`. Never commit the token.

## Steps

1. **Sync main.**

    ```bash
    git switch main
    git pull --ff-only
    git status --short   # must print nothing
    ```

2. **Check the release notes.** The canonical changelog is the root `CHANGELOG.md`. CI requires the docs copy to match.

    ```bash
    cmp CHANGELOG.md docs/CHANGELOG.md
    grep -n 'APP_VERSION' scripts/game_config.gd
    ```

    The newest `## [x.y.z]` heading must match `APP_VERSION` and the latest GitHub release.

3. **Build the site.**

    ```bash
    bash scripts/build_site.sh
    ```

    **Expected result:** `Built complete site into …/relay-server/public`. The MkDocs step runs with `--strict`, so a broken internal link or anchor stops the build.

4. **Confirm Wrangler and the bindings.**

    ```bash
    cd relay-server
    npx wrangler whoami
    npx wrangler deploy --dry-run
    ```

    **Expected result:** your account is listed and the dry run shows the `ROOMS` KV namespace and the `ASSETS` binding.

5. **Deploy.**

    ```bash
    npx wrangler deploy
    cd ..
    ```

    **Expected result:** Wrangler prints the uploaded asset count, the `biomechwar.kodade.com` custom domain and a new version ID. Record the version ID.

6. **Verify the live site.**

    ```bash
    bash scripts/check_site.sh
    ```

    **Expected result:** every line reads `PASS` and the script ends with `Site check passed`. It checks the landing page, health, room list, docs home, changelog, guide pages, search index, stylesheet, sitemap and the `/docs` redirect for the current `APP_VERSION`.

7. **Spot-check in a browser.** Open [the docs](https://biomechwar.kodade.com/docs/), search for "controller" and open the [download section](https://biomechwar.kodade.com/#download). It should offer the latest release for your platform.

## Roll back

`npx wrangler rollback` in `relay-server/` restores the previous Worker version, including its assets. Use `npx wrangler deployments list` to find version IDs. Run `scripts/check_site.sh` afterward.

## Keep the docs current

- Describe the shipped release, not plans. Put proposals in the [Roadmap](../ROADMAP.md).
- When UI labels, bindings, limits or pickups change, update the matching page in `docs/guide/`. Check labels against `scripts/main.gd`, `scripts/hud.gd` and `scripts/game_config.gd`.
- Mark untested behavior as still being playtested.
- Keep old URLs working. Top-level pages such as `PLAYING_MULTIPLAYER.md`, `DESKTOP_APPS.md` and `CHANGELOG.md` are linked from the landing page, the README and past release notes.
