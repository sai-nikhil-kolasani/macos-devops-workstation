# Architecture

```mermaid
flowchart TD
  B[bootstrap.sh<br/>single entry point, Bash 3.2] --> A[scripts/audit.sh read-only]
  B --> P[scripts/provision.sh plan + stages]
  B --> V[scripts/validate.sh]
  B --> C[scripts/configure-*.sh settings / git / ssh]
  B --> R[scripts/report.sh]
  P --> L[lib/common.sh logging, redaction, consent, retry, backup, managed block, checkpoint]
  C --> S[lib/settings.sh catalogue]
  P --> F[brewfiles/*.Brewfile + config/profiles/*.conf]
```

```text
bootstrap.sh            entry point / argument parsing / exit codes
lib/common.sh           shared safety primitives          lib/settings.sh  macOS settings catalogue
scripts/                audit · provision · validate · configure-{settings,git,ssh} · report
brewfiles/ config/profiles/   declarative inputs
tests/                  Bats suites (+ helpers/sandbox.bash fakes)   docs/  .github/
.state/                 runtime logs, reports, checkpoint, backups (git-ignored)
```

Stage order (dependency order): `clt → homebrew → shellenv → packages → python → extensions`. Each stage is idempotent, records a checkpoint when finished, and is skipped on `--resume`. Failures stop the run with a non-zero exit and recovery guidance; nothing is rolled back.

Design rules: Bash 3.2 only; no root; no sudo in scripts; consent kinds (`packages`, `shell`, `settings`, `git`, `ssh`, `auth`) are independent and non-interactive sessions default to "no"; dry-run paths never write; secrets are redacted before reaching logs; reports contain names/statuses, never values.
