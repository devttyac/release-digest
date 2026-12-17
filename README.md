<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/hero-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="assets/hero-light.svg">
  <img alt="release-digest hero banner showing four steps: collect monthly games, movies, TV, and Japanese anime; curate top 10 picks; format clean two-column cards; and deliver to your inbox with embedded cover art" src="assets/hero-light.svg" width="840">
</picture>

# release-digest

**release-digest sends one monthly email briefing of upcoming games, movies, TV shows, and anime straight to your inbox with posters embedded and every title linked to its listing. It gives busy subscribers a single reliable calendar without checking four separate sites, managing app accounts, or fighting broken webmail layouts.**

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Publish container image](https://img.shields.io/github/actions/workflow/status/devttyac/release-digest/docker-publish.yml?branch=main)](.github/workflows/docker-publish.yml)
[![Container: GHCR](https://img.shields.io/badge/ghcr.io-release--digest-blue.svg)](https://github.com/devttyac/release-digest/pkgs/container/release-digest)
[![Quick Start](https://img.shields.io/badge/docs-quick%20start-brightgreen.svg)](#quick-start)

[Demo](#above-the-fold-demo) · [Quick Start](#quick-start) · [Architecture](#architecture) · [Deployment](deploy/README.md) · [Security](SECURITY.md) · [Contributing](#contributing)

</div>

---

## Above-the-Fold Demo

![Rendered release-digest monthly email showing the Games section with two-column cards, popularity rank pills (#1–#10), release dates, platforms, short descriptions, and the highlighted Top Pick card](docs/screenshot.png)

*Caption: Monthly email output ("What's Dropping") displaying two-column light-theme cards, inline poster thumbnails, popularity ranks (`#1`–`#10`), release dates, platforms, short descriptions, and the highlighted Top Pick badge.*

---

## Why release-digest?

Tracking upcoming entertainment releases across games, theatrical films, television, and anime normally requires checking separate calendars where anime duplicates general movie or TV listings and regional dates spill across months. Automated newsletters often compound the problem by breaking across strict webmail clients or hiding poster artwork behind remote-image blocks. `release-digest` replaces manual checking with a single monthly inbox briefing (`What's Dropping — <Month> <Year>`) delivered on your chosen schedule with downtime catch-up, inline posters, and direct links to every title's listing.

---

## Key Features

| Feature | What It Does | Why It Matters |
|---|---|---|
| **Four-Category Consolidation** | Gathers upcoming games, theatrical movies, TV shows, and Japanese-language anime into four sections while removing anime titles from Movies and TV. | Subscribers scan every major release category in one briefing without duplicate anime entries crowding other lists. |
| **Strict Monthly Ranking** | Limits results to the target calendar month, merges duplicate regional listings, ranks up to 10 titles per category by popularity, and marks the `#1` entry as **Top Pick**. | Eliminates cross-month spillover and highlights the standout release in seconds even during busy months. |
| **Webmail-Safe Card Layout** | Formats each category as two-column cards showing release dates, platforms or format, `#1`–`#10` rank badges, and concise 105-character summaries. | Keeps rows aligned and legible in strict webmail clients without missing styles or unreadable dark-mode text. |
| **Inline Embedded Posters** | Bundles verified poster thumbnails directly inside the outgoing email alongside direct links to RAWG and TMDB pages. | Displays artwork immediately when mail clients block remote images by default while skipping invalid or oversized files. |
| **Hands-Off Monthly Scheduling** | Fires on your configured day and timezone, remembers the last sent month, catches up missed runs after downtime, optionally archives copies, and pings Uptime Kuma. | Prevents duplicate emails after restarts while alerting operators immediately if a monthly delivery fails. |

---

## Quick Start

Run `release-digest` with the prebuilt container image in three steps:

```bash
# 1. Clone the repository and create a restricted .env file (use bare values without quotes)
git clone https://github.com/devttyac/release-digest.git && cd release-digest && cp .env.example .env && chmod 600 .env
```

```bash
# 2. Dry-run to verify API fetch, HTML rendering, and attachment sizing without sending email
docker run --rm --env-file .env -e DRY_RUN=1 ghcr.io/devttyac/release-digest:latest once
```

```bash
# 3. Send a live one-shot digest (or run `docker compose up -d` for the monthly scheduler)
docker run --rm --env-file .env ghcr.io/devttyac/release-digest:latest once
```

Expected dry-run output:

```text
==> fetch
Wrote /tmp/release-digest-data.json — games=<N> movies=<N> tv=<N> anime=<N>
==> send
Embedded <N> images (<bytes> bytes)
DRY RUN — would send to 1 recipient(s): you@example.com, <total-bytes> bytes total
```

![Terminal recording showing release-digest rendering sample release JSON into standalone email HTML](assets/demo.gif)

*Offline terminal walkthrough rendering a sample JSON payload into email-ready HTML. Reproduce with [vhs](https://github.com/charmbracelet/vhs) using [`assets/demo.tape`](assets/demo.tape).*

To run locally in a Python virtual environment instead of Docker, install dependencies (`python3 -m venv .venv && ./.venv/bin/pip install -r requirements.txt`) and run `./.venv/bin/python fetch_releases.py` followed by `./.venv/bin/python send_digest.py --dry-run`. For Docker Compose, Dockge, systemd timer, and crontab instructions, read [deploy/README.md](deploy/README.md).

---

## Architecture

```mermaid
graph LR
  accDescr: Monthly pipeline starts in entrypoint.sh, runs scheduler.py or once mode, fetches releases from RAWG and TMDB via fetch_releases.py, renders HTML in render_digest.py, and sends inline posters over Gmail SMTP STARTTLS via send_digest.py with optional HTML and JSON archiving.
  Entry["entrypoint.sh"] --> Sched["scheduler.py or once"]
  Sched --> Fetch["fetch_releases.py"]
  APIs["RAWG + TMDB APIs"] --> Fetch
  Fetch --> Render["render_digest.py"]
  Render --> Send["send_digest.py"]
  Posters["Allowlisted Poster CDN"] --> Send
  Send --> SMTP["Gmail SMTP STARTTLS"]
  Send -. optional .-> Archive["HTML + JSON Archive"]
```

*End-to-end execution flow from container entrypoint and release fetching through HTML rendering, allowlisted poster embedding, and SMTP delivery.*

1. **Dispatch & Schedule (`entrypoint.sh`, `scheduler.py`):** Accepts `scheduler` (default) or `once` (exits `64` on unknown mode). In `scheduler` mode, `scheduler.py` verifies `STATE_FILE` writability before starting, seeds the current `YYYY-MM` month on first boot unless `RUN_ON_START` is set, polls at least hourly, catches up missed months, kills hung runs after `1800s`, and pings `UPTIME_KUMA_PUSH_URL` with sticky failure state.
2. **Fetch, Filter & Rank (`fetch_releases.py`):** Resolves `[first_day, last_day]` for the target `YYYY-MM` month, looks up TMDB's `hentai` keyword ID, queries RAWG (`/api/games`) and TMDB (`/3/discover/movie`, `/3/discover/tv`, plus Japanese-language animation `with_genres=16`, `with_original_language=ja`), checks for HTTP-200 API error payloads, clips dates locally, deduplicates normalized title-and-date keys, caps each category at 10 cards while guaranteeing the `#1` popularity `top_pick` a slot, removes anime IDs from `movies` and `tv`, and enriches synopses only for retained cards.
3. **Render (`render_digest.py`):** Reads the digest JSON with Python's standard library, omits empty categories, clamps blurbs at word boundaries to `105` characters, and builds light-theme HTML.
4. **Embed & Send (`send_digest.py`):** Validates comma-separated recipients, fetches `w185` TMDB and `420`-wide RAWG posters from allowlisted HTTPS hosts, verifies magic bytes (`jpeg`, `png`, `gif`, `webp`), attaches inline `cid:` parts within `2 MB` per-image and `20 MB` total caps, optionally writes remote-URL HTML and JSON archives to `ARCHIVE_DIR`, and delivers via `smtp.gmail.com:587` (`STARTTLS`) unless `--dry-run` is active.

<details>
<summary>Configuration: environment variables and CLI flags</summary>

### Environment Variables

| Variable | Default | Purpose |
|---|---|---|
| `TMDB_API_KEY` | Required | TMDB v3 32-hex API key (not the Read Access Token). |
| `RAWG_API_KEY` | Required | RAWG API key from `rawg.io/apidocs`. |
| `GMAIL_ADDRESS` | Required | Sending Gmail address for SMTP login and `From` header. |
| `GMAIL_APP_PASSWORD` | Required | Google App Password (whitespace stripped automatically). |
| `DIGEST_RECIPIENT` | Required | Single email or comma-separated list; invalid entries warn and skip. |
| `DIGEST_MONTH` | Unset (current month) | Target `YYYY-MM` override in `once` mode. |
| `ARCHIVE_DIR` | Unset (`/archive` in `compose.yaml`) | Directory saving `release-digest-YYYY-MM.html` (remote poster URLs) and `.json`. |
| `DRY_RUN` | Unset | Any non-empty value builds MIME parts and logs byte count without sending. |
| `TZ` | `Etc/UTC` (`Asia/Singapore` in `compose.yaml`) | Local wall-clock timezone for `scheduler.py`. |
| `RUN_DAY` / `RUN_HOUR` / `RUN_MINUTE` | `1` / `8` / `0` | Monthly trigger schedule (`RUN_DAY` clamped to month length). |
| `RUN_ON_START` | Unset | Any non-empty value triggers an immediate send on scheduler startup. |
| `STATE_FILE` | `/state/last-run` | Durable file recording the last sent `YYYY-MM` month. |
| `ENTRYPOINT_PATH` | `/app/entrypoint.sh` in Docker / local `entrypoint.sh` | Executable invoked by `scheduler.py` in `once` mode. |
| `UPTIME_KUMA_PUSH_URL` | Unset | Optional HTTP/HTTPS push monitor URL for `up`/`down` status and heartbeats. |

### CLI Flags & Entrypoints

| Script / File | Arguments & Flags | Role |
|---|---|---|
| `entrypoint.sh` | `[scheduler \| once]` | Container entrypoint; defaults to `scheduler`, exits `64` on invalid mode. |
| `fetch_releases.py` | `[YYYY-MM] [--out PATH]` | Fetches and ranks releases to JSON (default `/tmp/release-digest-data.json`). |
| `render_digest.py` | `[json_path] [--out PATH]` | Renders email-safe HTML offline (default `/tmp/release-digest-email.html`). |
| `send_digest.py` | `[json_path] [--to ADDRESS] [--subject-suffix TEXT] [--dry-run] [--archive-dir DIR]` | Embeds allowlisted posters, optionally archives outputs, and sends via SMTP. |
| `scheduler.py` | Environment-configured | Hourly poll loop with `1800s` child timeout and downtime catch-up. |

</details>

<details>
<summary>Engineering safeguards: webmail resilience, SSRF defense, and state safety</summary>

- **Inline CSS & `bgcolor` fallback:** `render_digest.py` omits `<style>` blocks, applies inline CSS plus `bgcolor` attributes (`#f6f5fa` page, `#ffffff` cards, `#f3f0ff` Top Pick), and uses dark text (`#17141f`, `#6a6480`, `#6f6a85`) so stripped backgrounds remain readable.
- **Equal-height `<td>` cards:** Each card is rendered directly as a `width="50%"` table cell inside a `role="presentation"` table rather than a nested table, preventing floating gaps beside taller cards.
- **Integer-coerced upstream IDs:** `enrich_tmdb_overviews` and `enrich_game_descriptions` coerce upstream IDs via `int(...)` before constructing detail URLs.
- **SSRF-allowlisted image fetch:** `is_allowed_image_url` restricts downloads to HTTPS URLs on `image.tmdb.org` and `media.rawg.io`, while `sniff_image_subtype` checks magic bytes instead of trusting `Content-Type`.
- **Non-root execution (`uid 10001`):** `Dockerfile` runs as user `digest` (`uid 10001`); host bind mounts for `/state` must be writable by `10001:10001` or `scheduler.py` exits immediately to prevent resend loops.

</details>

---

## Roadmap / FAQ

<details>
<summary>Why does the container refuse to start when the state directory is read-only?</summary>

`scheduler.py` calls `ensure_state_writable()` on startup. Without durable writes to `STATE_FILE` (`/state/last-run`), a container restart could resend the current month's email repeatedly. Refusing to start prevents accidental mail loops.

</details>

<details>
<summary>Why does first boot not send an email immediately?</summary>

When `STATE_FILE` does not exist and `RUN_ON_START` is unset, `scheduler.py` seeds the current `YYYY-MM` month and waits for the following month so initial deployment never sends unexpectedly. Set `RUN_ON_START=1` temporarily for an immediate test send, then remove it and recreate the container.

</details>

<details>
<summary>Why does TMDB fail with Invalid API key?</summary>

`fetch_releases.py` passes `TMDB_API_KEY` as the v3 `api_key` query parameter, which requires the 32-character hex API Key rather than the longer TMDB API Read Access Token. When using Docker `--env-file` or Compose, write bare values without quotation marks because Docker passes quotes literally.

</details>

---

## Contributing

1. Fork the repository and create a feature branch (`git checkout -b feat/your-change`).
2. Verify Python syntax and offline CLI entrypoints (`python3 -m py_compile fetch_releases.py render_digest.py send_digest.py scheduler.py` and `python3 render_digest.py --help`).
3. Open a pull request describing the change and observed verification output.

## License

Released under the [MIT License](LICENSE).

## Security

For supported versions, private vulnerability reporting, and scope boundaries, read [SECURITY.md](SECURITY.md).
