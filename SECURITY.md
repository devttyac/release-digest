# Security Policy

## Supported Versions

Security fixes are applied to the active `main` branch and published to the latest container image (`ghcr.io/devttyac/release-digest:latest`).

| Version / Target | Supported |
|---|---|
| `main` branch | Yes |
| `ghcr.io/devttyac/release-digest:latest` | Yes |
| Older commits / unmaintained tags | No |

## Reporting a Vulnerability

Please report security issues privately using **GitHub Private Vulnerability Reporting** (`Security` -> `Advisories` -> `Report a vulnerability` in `devttyac/release-digest`). Do not open public GitHub issues for suspected security vulnerabilities.

When submitting a report:
- Use **synthetic test vectors only**. Never include real API keys, Gmail App Passwords, live recipient email addresses, or production logs.
- Include reproduction steps, affected file/module, and expected vs. actual behavior.

## In-Scope Security Issues

- SSRF or image-allowlist bypasses in poster downloading (`send_digest.py`)
- HTML or email header injection in rendered digests or recipient parsing (`render_digest.py`, `send_digest.py`)
- Credential or environment-secret leakage in logs, archives, or container images
- Container privilege escalation or entrypoint/state-file safety issues (`Dockerfile`, `entrypoint.sh`, `scheduler.py`)

## Out of Scope

- Upstream outages, rate limits, or metadata errors from RAWG, TMDB, or Gmail SMTP
- Self-hoster misconfiguration (such as world-readable `.env` permissions, exposed host directories, or weak third-party SMTP credentials)
- Vulnerabilities requiring prior local root or container-host compromise
