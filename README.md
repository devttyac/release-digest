<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/hero-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="assets/hero-light.svg">
  <img alt="release-digest four-stage pipeline banner showing Fetch, Rank, Render, and Deliver" src="assets/hero-light.svg" width="840">
</picture>

# release-digest

**release-digest fetches upcoming games, movies, TV, and anime each month from RAWG and TMDB, ranks titles per category, renders an inline-styled HTML digest, and emails it over Gmail SMTP with embedded posters. It targets self-hosters who want reliable monthly digests without databases or inbound ports.**

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Publish container image](https://img.shields.io/github/actions/workflow/status/devttyac/release-digest/docker-publish.yml?branch=main)](.github/workflows/docker-publish.yml)
[![Container: GHCR](https://img.shields.io/badge/ghcr.io-release--digest-blue.svg)](https://github.com/devttyac/release-digest/pkgs/container/release-digest)
[![Quick Start](https://img.shields.io/badge/docs-quick%20start-brightgreen.svg)](#quick-start)

[Demo](#above-the-fold-demo) · [Quick Start](#quick-start) · [Architecture](#architecture) · [Deployment](deploy/README.md) · [Contributing](#contributing)

</div>

---

## Above-the-Fold Demo

![Offline terminal walkthrough rendering a sample digest into inline-styled HTML with render_digest.py](assets/demo.gif)

> Caption: Running `render_digest.py` offline against a sample JSON payload to produce inline-styled, email-safe HTML without API keys or network calls.

---

## Why release-digest?

Email clients routinely strip `<style>` blocks, collapse flexbox layouts, invert dark-theme text onto white backgrounds, and block remote poster URLs by default. `release-digest` prevents these failures by rendering light-theme, inline-styled HTML tables and embedding allowlisted CDN posters directly as inline `cid:` attachments. You can run it as a long-lived monthly scheduler container or as a one-shot job under systemd or cron with no external database and no exposed ports.

---

## Key Features

| Feature | What It Does | Why It Matters |
|---|---|---|
| **Multi-Source Aggregation** | Queries RAWG (`/api/games`) for games and TMDB (`/3/discover/movie`, `/3/discover/tv`) for theatrical movies, TV, and Japanese-language anime (`genre 16`, `ja`). | Consolidates four release calendars into a single monthly briefing without duplicate anime entries in Movies or TV. |
| **Deterministic Data Hygiene** | Clips TMDB dates locally to the target month, collapses near-duplicate titles, filters `hentai` via runtime keyword lookup, and preserves the category **Top Pick** within a 10-card cap. | Eliminates cross-month leakage, redundant regional listings, and truncated API error payloads disguised as empty months. |
| **Email-Safe HTML Rendering** | Generates two-column equal-height `<table>` cards using inline CSS, `bgcolor` attributes, light `#f6f5fa` / `#ffffff` surfaces, and `105`-character word-boundary blurbs. | Displays cleanly in strict webmail sanitizers such as Proton Mail without `<style>` support or ragged card rows. |
| **Allowlisted `cid:` Embedding** | Fetches `w185` TMDB and `420`-wide RAWG posters over HTTPS only from `image.tmdb.org` and `media.rawg.io`, sniffs magic bytes, enforces `2 MB` / `20 MB` caps, and attaches inline MIME parts. | Bypasses remote-image blocking in mail clients while blocking SSRF redirects and non-image responses. |
| **Crash-Safe Monthly Scheduler** | Seeds `/state/last-run` on first boot without sending, polls hourly, catches up missed months, kills hung runs after `1800s`, and pings Uptime Kuma push monitors. | Prevents duplicate emails after container restarts while keeping failed sends visible instead of clearing monitor alerts. |

---

## Quick Start

Deploy the prebuilt `ghcr.io/devttyac/release-digest:latest` image in three steps:

```bash
# 1. Clone and configure credentials (.env is gitignored; use bare values without quotes)
git clone https://github.com/devttyac/release-digest.git
cd release-digest
cp .env.example .env && chmod 600 .env
```

```bash
# 2. Verify end-to-end fetch, render, and attachment sizing without sending email
docker run --rm --env-file .env -e DRY_RUN=1 ghcr.io/devttyac/release-digest:latest once
```

```bash
# 3. Execute a live one-shot send, or launch the monthly scheduler via Docker Compose
docker run --rm --env-file .env ghcr.io/devttyac/release-digest:latest once
```

Expected dry-run output format:

```text
==> fetch
Wrote /tmp/release-digest-data.json — games=<N> movies=<N> tv=<N> anime=<N>
==> send
Embedded <N> images (<bytes> bytes)
DRY RUN — would send to 1 recipient(s): you@example.com, <total-bytes> bytes total
```

To run locally without Docker, create a virtual environment (`python3 -m venv .venv && ./.venv/bin/pip install -r requirements.txt`) and execute `./.venv/bin/python fetch_releases.py` followed by `./.venv/bin/python send_digest.py --dry-run`. To regenerate the terminal recording above using [VHS](https://github.com/charmbracelet/vhs), run `vhs assets/demo.tape` from the repository root. For Docker Compose, Dockge, systemd timer, and crontab instructions, read [deploy/README.md](deploy/README.md).

---

## Architecture

```mermaid
graph LR
  accDescr: Monthly digest pipeline triggered by scheduler or one-shot mode, fetching releases from RAWG and TMDB, rendering inline HTML, embedding allowlisted CDN posters, and sending via Gmail SMTP.
  Entry["entrypoint.sh"] --> Fetch["fetch_releases.py"]
  APIs["RAWG + TMDB APIs"] --> Fetch
  Fetch --> Render["render_digest.py"]
  Fetch --> Send["send_digest.py"]
  Render --> Send
  CDNs["Allowlisted Image CDNs"] --> Send
  Send --> SMTP["Gmail SMTP STARTTLS"]
  Send --> Archive["HTML / JSON Archive"]
```

*Diagram caption: Execution flows from `entrypoint.sh` through independent fetch, render, and send stages, with optional HTML and JSON archiving.*

1. **Dispatch (`entrypoint.sh` and `scheduler.py`):** Defaults to `scheduler` mode for Docker Compose and Dockge, or accepts `once` for systemd timers, cron, and manual invocations. Before entering the hourly loop, `scheduler.py` probes `STATE_FILE` writability and exits if the volume is read-only.
2. **Fetch and Rank (`fetch_releases.py`):** Queries RAWG and TMDB for the target `YYYY-MM` window, validates JSON responses for HTTP-200 API error payloads, clips release dates locally, deduplicates near-identical names, ranks up to 10 items per category while guaranteeing the top popularity item a slot, and enriches synopses only for retained cards.
3. **Render (`render_digest.py`):** Reads the JSON payload and builds a light-theme email layout using pure Python standard library modules. Empty categories are omitted rather than printed as empty placeholders.
4. **Embed and Send (`send_digest.py`):** Validates comma-separated recipients, downloads posters from allowlisted hosts with magic-byte verification (`jpeg`, `png`, `gif`, `webp`), attaches them as inline `cid:` MIME parts, optionally writes remote-URL HTML and JSON archives, and delivers via `smtp.gmail.com:587` unless `--dry-run` is set.

<details>
<summary>Configuration: environment variables, CLI flags, and repository layout</summary>

### Environment Variables

| Variable | Default | Purpose |
|---|---|---|
| `TMDB_API_KEY` | Required | TMDB API Key (v3 auth, 32 hex characters — not the Read Access Token). |
| `RAWG_API_KEY` | Required | RAWG API key from `rawg.io/apidocs`. |
| `GMAIL_ADDRESS` | Required | Sending Gmail address for SMTP login and `From` header. |
| `GMAIL_APP_PASSWORD` | Required | Google App Password (spaces are stripped automatically). |
| `DIGEST_RECIPIENT` | Required | One email address or a comma-separated list; malformed entries are warned and skipped. |
| `DIGEST_MONTH` | Current month | Override target month using `YYYY-MM` format in `once` mode. |
| `ARCHIVE_DIR` | Unset | Directory where `release-digest-YYYY-MM.html` (remote image URLs) and `.json` are saved. |
| `DRY_RUN` | Unset | Any non-empty value builds the MIME message and logs byte size without sending SMTP mail. |
| `TZ` | `Etc/UTC` | Container timezone controlling local wall-clock scheduling (`Asia/Singapore` in `compose.yaml`). |
| `RUN_DAY` / `RUN_HOUR` / `RUN_MINUTE` | `1` / `8` / `0` | Monthly trigger day and time in `scheduler.py` (clamped to month length). |
| `RUN_ON_START` | Unset | Non-empty value triggers an immediate send on startup instead of seeding state only. |
| `STATE_FILE` | `/state/last-run` | Durable file storing the last sent `YYYY-MM` month. |
| `ENTRYPOINT_PATH` | `./entrypoint.sh` | Path invoked by `scheduler.py` when launching a `once` run. |
| `UPTIME_KUMA_PUSH_URL` | Unset | Optional push-monitor URL receiving `up` / `down` status updates and hourly heartbeats. |

### CLI Usage

| Script / File | Arguments & Flags | Role |
|---|---|---|
| `entrypoint.sh` | `[scheduler \| once]` | Container entrypoint; defaults to `scheduler`, exits `64` on unknown mode. |
| `fetch_releases.py` | `[YYYY-MM] [--out PATH]` | Fetches and ranks releases to JSON (default `/tmp/release-digest-data.json`). |
| `render_digest.py` | `[json_path] [--out PATH]` | Renders email-safe HTML offline using Python stdlib (default `/tmp/release-digest-email.html`). |
| `send_digest.py` | `[json_path] [--to ADDRESS] [--subject-suffix TEXT] [--dry-run] [--archive-dir DIR]` | Downloads allowlisted posters, embeds `cid:` parts, archives outputs, and sends via SMTP. |
| `scheduler.py` | Environment-configured | Long-running loop checking state hourly with a `1800s` child timeout. |
| `compose.yaml` | — | Compose stack mounting `./state:/state` and `./archive:/archive`. |
| `deploy/` | — | Host deployment guide, systemd `.service` + `.timer` units, and crontab example. |

</details>

<details>
<summary>Engineering safeguards: email rendering, data rules, and SSRF protection</summary>

- **Zero `<style>` dependencies:** Inline styles and `bgcolor` attributes ensure cards stay legible when clients strip stylesheets or background colors.
- **Equal-height table cards:** Each card is rendered directly as a `<td>` cell (`width="50%"`) inside a presentation table rather than a nested table, preventing floating gaps next to taller adjacent cards.
- **Integer-coerced upstream IDs:** `enrich_tmdb_overviews` and `enrich_game_descriptions` coerce upstream IDs via `int(...)` before constructing detail request URLs.
- **Host-allowlisted image fetching:** `is_allowed_image_url` restricts poster downloads strictly to `https://image.tmdb.org` and `https://media.rawg.io`, while `sniff_image_subtype` inspects magic bytes instead of trusting `Content-Type`.
- **Non-root execution:** The container image creates and runs as user `digest` (`uid 10001`); host bind mounts must be owned by `10001:10001` or the scheduler refuses to start.

</details>

---

## Visual Proof

<div align="center">
  <img src="docs/screenshot.png" alt="Rendered Games section of the release-digest email showing two-column cards, poster thumbnails, release dates, platforms, popularity ranks, and the Top Pick badge" width="680">
</div>

*Email rendering sample from `docs/screenshot.png`: two-column light-theme cards with embedded thumbnails, within-category popularity ranks (`#1`–`#10`), and the highlighted `Top Pick` badge.*

---

## Roadmap / FAQ

<details>
<summary>Why does the container refuse to start if the state directory is not writable?</summary>

`scheduler.py` executes `ensure_state_writable()` before scheduling any work. Without durable state persistence in `STATE_FILE` (`/state/last-run`), a container restart could repeatedly send duplicate monthly emails. Failing fast prevents accidental mail loops.

</details>

<details>
<summary>Why does first boot not send an email immediately?</summary>

When `STATE_FILE` does not exist and `RUN_ON_START` is unset, `scheduler.py` records the current `YYYY-MM` month and waits for the following month so initial deployment never triggers an unexpected send. Set `RUN_ON_START=1` temporarily for an immediate verification run, then remove it and recreate the container.

</details>

<details>
<summary>Why does TMDB authentication fail with Invalid API key?</summary>

`fetch_releases.py` passes `TMDB_API_KEY` as the v3 `api_key` query parameter, which expects the 32-character hex API Key rather than the longer TMDB API Read Access Token. When running via Docker `--env-file` or Compose, omit quotation marks around values because Docker passes quotes literally.

</details>

---

## Contributing

1. Fork the repository and create a feature branch (`git checkout -b feat/your-change`).
2. Verify Python syntax and offline CLI entrypoints (`python3 -m py_compile fetch_releases.py render_digest.py send_digest.py scheduler.py` and `python3 render_digest.py --help`).
3. Open a pull request describing the change and observed verification output.

## License

Released under the [MIT License](LICENSE).
