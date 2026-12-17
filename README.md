<div align="center">

# release-digest

release-digest delivers a monthly email briefing of upcoming games, movies, TV shows, and anime with embedded cover art straight to subscribers.

[![Publish container image](https://img.shields.io/github/actions/workflow/status/devttyac/release-digest/docker-publish.yml?branch=main&style=flat-square)](.github/workflows/docker-publish.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg?style=flat-square)](LICENSE)
[![Python 3.10+](https://img.shields.io/badge/python-3.10%2B-blue.svg?style=flat-square)](requirements.txt)

[Quick Start](#quick-start) · [How It Works](#architecture) · [Deploy Guide](deploy/README.md) · [Security](SECURITY.md) · [License](LICENSE)

<br>

<img alt="Release Digest monthly HTML email briefing showing categorized releases with inline cover art and Top Pick highlight" src="docs/screenshot.png" width="840">

</div>

## Why release-digest?

Tracking upcoming entertainment across four separate calendars wastes time because anime entries duplicate general film and TV listings while regional dates spill across months. Many automated newsletters also collapse in strict webmail clients or hide cover art behind remote-image blockers. `release-digest` replaces manual checks with one ranked monthly briefing carrying inline artwork, missed-run catch-up, and optional health alerts.

<table>
  <tr>
    <th width="50%">Input</th>
    <th width="50%">Output</th>
  </tr>
  <tr>
    <td width="50%"><strong>RAWG &amp; TMDB Feeds</strong><br>Queries monthly games, theatrical films, TV, and Japanese anime.</td>
    <td width="50%"><strong>Curated Top 10 Lists</strong><br>Removes anime from Movies/TV and flags the #1 Top Pick.</td>
  </tr>
  <tr>
    <td width="50%"><strong>Remote Poster URLs</strong><br>Downloads verified thumbnails from allowlisted media hosts.</td>
    <td width="50%"><strong>Webmail-Safe Email</strong><br>Embeds artwork inline into light-theme HTML and plain text.</td>
  </tr>
  <tr>
    <td width="50%"><strong>Schedule &amp; State File</strong><br>Tracks your configured timezone and last-sent calendar month.</td>
    <td width="50%"><strong>Reliable Monthly Delivery</strong><br>Catches up missed runs after downtime and pings Uptime Kuma.</td>
  </tr>
</table>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/deliverable-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="assets/deliverable-light.svg">
  <img alt="Three-column Release Digest pipeline: 01 Collect and Dedupe from RAWG and TMDB v3 feeds, 02 Render Email with inline CSS tables and zero style tags, and 03 Embed and Deliver allowlisted CDN posters via STARTTLS SMTP or DRY_RUN=1" src="assets/deliverable-light.svg" width="840">
</picture>

## Quick Start

1. **Clone and configure API keys:** Create `.env` with restricted permissions and set `TMDB_API_KEY` (32-character v3 API key, not the Read Access Token) and `RAWG_API_KEY` using bare `KEY=value` lines without quotes before running a dry-run.

```bash
git clone https://github.com/devttyac/release-digest.git && cd release-digest && cp .env.example .env && chmod 600 .env
```

2. **Run a dry-run verification:** Fetch live release data, render the HTML digest, and verify inline poster sizing without sending email.

```bash
docker run --rm --env-file .env -e DRY_RUN=1 ghcr.io/devttyac/release-digest:latest once
```

Expected output:

```text
==> fetch
Wrote /tmp/release-digest-data.json — games=<N> movies=<N> tv=<N> anime=<N>
==> send
Embedded <N> images (<bytes> bytes)
DRY RUN — would send to 1 recipient(s): you@example.com, <total-bytes> bytes total
```

3. **Send live or start the monthly scheduler:** Add `GMAIL_ADDRESS`, `GMAIL_APP_PASSWORD` (Google App Password), and `DIGEST_RECIPIENT` to `.env`, then trigger a one-shot send or start Docker Compose.

```bash
docker run --rm --env-file .env ghcr.io/devttyac/release-digest:latest once
```

For continuous monthly scheduling, run `docker compose up -d` with host `./state` and `./archive` directories owned by `uid 10001`. First boot seeds `/state/last-run` for the current month without sending unless `RUN_ON_START=1` is set.

> [!TIP]
> Running locally without Docker? Install dependencies into a Python 3.10+ virtual environment (`python3 -m venv .venv && ./.venv/bin/pip install -r requirements.txt`) and run `./.venv/bin/python fetch_releases.py` followed by `./.venv/bin/python send_digest.py --dry-run`. For Dockge, systemd timer, and crontab configurations, read [deploy/README.md](deploy/README.md).

![Offline dry-run terminal demo rendering the monthly release digest](assets/demo.gif)

*Reproducible [Charmbracelet `vhs` tape](assets/demo.tape) running `render_digest.py` offline against synthetic digest data.*

## Architecture

```mermaid
graph LR
  accDescr: Monthly pipeline fetches RAWG and TMDB v3 feeds, clips to the target month, deduplicates and ranks the Top 10 items per category, renders Proton-safe inline table HTML and plain text, embeds allowlisted CDN posters as inline cid attachments, and sends over STARTTLS SMTP or writes a DRY_RUN archive.
  RAWG["RAWG Games API"] --> Fetch["Collect and Dedupe"]
  TMDB["TMDB v3 API"] --> Fetch
  Fetch --> JSON["Ranked Digest JSON"]
  JSON --> Render["Inline Table Renderer"]
  Render --> Send["Allowlisted CID Embedder"]
  Send -->|"SMTP STARTTLS"| Inbox["Email Inbox"]
  Send -->|"DRY_RUN=1"| Archive["Archived HTML Copy"]
```
*End-to-end monthly pipeline from API collection and Top 10 ranking through sanitizer-safe email rendering and inline CID poster delivery.*

1. **Dispatch & Schedule (`entrypoint.sh`, `scheduler.py`):** Accepts `scheduler` (default) or `once` (exits `64` on invalid mode). In `scheduler` mode, `scheduler.py` verifies `STATE_FILE` writability on startup, seeds the current `YYYY-MM` month on first boot unless `RUN_ON_START` is set, polls at least every `3600s`, catches up missed months, terminates hung runs after `1800s`, and pings `UPTIME_KUMA_PUSH_URL` with sticky failure state.
2. **Fetch, Filter & Rank (`fetch_releases.py`):** Resolves `[first_day, last_day]` for the target `YYYY-MM` month, looks up TMDB's `hentai` keyword ID, queries RAWG (`/api/games`) and TMDB (`/3/discover/movie`, `/3/discover/tv`, and Japanese-language animation `with_genres=16`, `with_original_language=ja`), checks HTTP-200 API error payloads, clips dates locally, deduplicates normalized title-and-date keys, caps each category at `10` items while keeping the `#1` `top_pick`, removes anime IDs from `movies` and `tv`, and enriches synopses only for retained cards.
3. **Render (`render_digest.py`):** Reads the digest JSON with Python's standard library, omits empty categories, clamps blurbs at word boundaries to `105` characters, and generates inline-CSS light-theme HTML.
4. **Embed & Send (`send_digest.py`):** Parses comma-separated recipients, fetches `w185` TMDB and `420`-wide RAWG posters from allowlisted HTTPS hosts, verifies magic bytes (`jpeg`, `png`, `gif`, `webp`), attaches inline `cid:` parts within `2 MB` per-image and `20 MB` total caps, optionally writes remote-URL HTML and JSON archives to `ARCHIVE_DIR`, and delivers via `smtp.gmail.com:587` (`STARTTLS`) unless `--dry-run` is active.

<details>
<summary>Configuration: environment variables and CLI flags</summary>

### Environment Variables

| Variable | Default | Purpose |
|---|---|---|
| `TMDB_API_KEY` | Required | TMDB v3 32-hex API key (not the Read Access Token). |
| `RAWG_API_KEY` | Required | RAWG API key from `rawg.io/apidocs`. |
| `GMAIL_ADDRESS` | Required for live send | Sending Gmail address for SMTP login and `From` header. |
| `GMAIL_APP_PASSWORD` | Required for live send | Google App Password (whitespace stripped automatically). |
| `DIGEST_RECIPIENT` | Required for live send | Single address or comma-separated list; malformed entries warn and skip. |
| `DIGEST_MONTH` | Unset (current month) | Target `YYYY-MM` override in `once` mode. |
| `ARCHIVE_DIR` | Unset (`/archive` in `compose.yaml`) | Directory saving `release-digest-YYYY-MM.html` (remote poster URLs) and `.json`. |
| `DRY_RUN` | Unset | Any non-empty value builds MIME parts and logs total bytes without sending. |
| `TZ` | `Etc/UTC` (`Asia/Singapore` in `compose.yaml`) | Local wall-clock timezone for `scheduler.py`. |
| `RUN_DAY` / `RUN_HOUR` / `RUN_MINUTE` | `1` / `8` / `0` | Monthly trigger schedule (`RUN_DAY` clamped to month length). |
| `RUN_ON_START` | Unset | Any non-empty value triggers an immediate send on scheduler startup. |
| `STATE_FILE` | `/state/last-run` | Durable file recording the last sent `YYYY-MM` month. |
| `ENTRYPOINT_PATH` | `entrypoint.sh` (`/app/entrypoint.sh` in Docker) | Executable invoked by `scheduler.py` for `once` runs. |
| `UPTIME_KUMA_PUSH_URL` | Unset | Optional HTTP/HTTPS push monitor URL for `up`/`down` status and heartbeats. |

### CLI Flags & Entrypoints

| Script / File | Arguments & Flags | Role |
|---|---|---|
| `entrypoint.sh` | `[scheduler \| once]` | Container entrypoint; defaults to `scheduler`, exits `64` on invalid mode. |
| `fetch_releases.py` | `[month] [--out PATH]` | Fetches and ranks releases to JSON (default `/tmp/release-digest-data.json`). |
| `render_digest.py` | `[json_path] [--out PATH]` | Renders email-safe HTML offline (default `/tmp/release-digest-email.html`). |
| `send_digest.py` | `[json_path] [--to ADDRESS] [--subject-suffix TEXT] [--dry-run] [--archive-dir DIR]` | Embeds allowlisted posters, optionally archives outputs, and sends via SMTP. |
| `scheduler.py` | Environment-configured | Hourly poll loop with `1800s` child timeout and downtime catch-up. |

</details>

<details>
<summary>Engineering safeguards: webmail resilience, SSRF defense, and state safety</summary>

- **Inline CSS & `bgcolor` fallback:** `render_digest.py` omits `<style>` blocks, inlines every style, pairs `bgcolor` attributes (`#f6f5fa` page, `#ffffff` cards, `#f3f0ff` Top Pick) with dark ink (`#17141f`, `#6a6480`, `#6f6a85`) so stripped styles remain readable, and renders equal-height `width="50%"` table cells.
- **Integer-coerced upstream IDs:** `enrich_tmdb_overviews` and `enrich_game_descriptions` coerce upstream IDs with `int(...)` before constructing detail URLs.
- **SSRF-allowlisted poster fetch:** `is_allowed_image_url` restricts downloads to `https://` URLs on `image.tmdb.org` and `media.rawg.io`, while `sniff_image_subtype` inspects magic bytes rather than trusting `Content-Type`.
- **Non-root container & state lock:** `Dockerfile` runs on `python:3.12-slim` as `digest` (`uid 10001`). `scheduler.py` runs `ensure_state_writable()` at startup and refuses to run if `STATE_FILE` cannot be written, preventing duplicate sends across restarts.
- **Non-fatal archive & monitor handling:** Failed archive writes or `UPTIME_KUMA_PUSH_URL` ping failures log warnings without blocking digest delivery.

</details>

## Contributing

1. Fork the repository and create a branch (`git checkout -b feat/your-change`).
2. Verify Python syntax and offline rendering (`python3 -m py_compile fetch_releases.py render_digest.py send_digest.py scheduler.py` and `python3 render_digest.py --help`), and test live fetching with `DRY_RUN=1`.
3. Open a pull request describing the change and observed verification output.

## License

Released under the [MIT License](LICENSE).

## Security

Read [SECURITY.md](SECURITY.md) for supported targets, private vulnerability reporting instructions (synthetic test vectors only), and scope boundaries.

<!-- readme-craft:style=deliverable-showcase palette=paper-and-ink layout=centered-deliverable diagram=minimalist-3col -->
