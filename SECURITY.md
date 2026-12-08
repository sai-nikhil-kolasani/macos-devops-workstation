# Security policy

## Reporting a vulnerability

Please report privately via the repository's **Security → Report a vulnerability** feature (GitHub private advisories) once published — placeholder until publication. Do not open public issues for vulnerabilities.

## Security design

- No secrets are read, stored or committed. Sensitive environment variables are detected by *name* only. Private keys are never read.
- Logs and reports pass through a redaction filter (tokens, bearer values, passwords, private-key markers).
- No `sudo`, no root, no disabling SIP/Gatekeeper/FileVault/firewall. Homebrew's own installer is downloaded to a temp file and run directly in the user's terminal; no `curl | sh`.
- The Homebrew installer is fetched from its official repository over HTTPS into a private temp file and run directly (never piped to a shell). Homebrew publishes no checksum for it, so its integrity rests on TLS and the official source.
- CI definitions use minimal permissions and actions pinned to full commit SHAs; Dependabot proposes updates.
- Every workstation change needs explicit consent; non-interactive sessions default to *no*. Backups precede edits.
- Runtime state (`.state/`) is git-ignored.

## Review checklist for contributors

No personal data, absolute home paths, hostnames, emails or tokens in any file; no network calls beyond official package sources; no new privileged operations without discussion.
