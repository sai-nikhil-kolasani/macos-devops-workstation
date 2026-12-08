# Changelog

## [Unreleased]

### Added
- Date-based Node.js lifecycle validation from the official release schedule and Python status from the official release cycle; unverifiable status is WARN, never PASS.
- Post-provision shell reload and fresh-Terminal validation instructions.
- Clean SQLite/PowerShell version reporting; validation output redacts home and temp paths.
- `bootstrap.sh` single entry point: `--audit`, `--dry-run`, `--apply`, `--validate`, `--resume`, `--configure`, `--report`.
- Profiles: student, developer, devops, ai-developer, devops-ai; Brewfile manifests with existing-install detection.
- Read-only audit and macOS settings review with per-setting consent.
- Git/GitHub and SSH guided setup (consent required), managed-block shell edits with backups.
- Bats test-suite (static, mocked engine, safety) and CI workflow definition.
- Beginner documentation including Windows-to-macOS guidance.
- `--approve-packages` / `--approve-shell` flags (each satisfies only its own consent) and a native hidden-password dialog (`SUDO_ASKPASS`) for the Homebrew installer when no TTY exists.

- Interactive menu (no arguments), `--approve-auth`, `--start-ollama`, disk-space preflight (10 GB), interrupt/resume guidance and a final stage summary.
- Smoke tests: temporary Git repository, SQLite file database, native arm64 check, Python final-release check, Copilot CLI/`gh` account relationship, optional temporary localhost Ollama API check.
- MIT `LICENSE`, pinned CI actions on Apple Silicon runners, Dependabot config.
- `tests/acceptance.bats`: all five profiles, failure and recovery simulations, menu and documentation-command checks.

### Changed
- Colors only on terminals and never with `NO_COLOR`; output labels `[ OK ]`, `[WARN]`, `[FAIL]`; validation results are `PASS`/`FAIL`/`WARN`/`SKIP`/`NOT TESTED`.
- `--audit` snapshot behaviour documented; missing uv or VS Code during apply now fails the stage instead of being skipped.

### Fixed
- Python stage ignores the system Python and installs a uv-managed one.
- Validator handles Ollama's not-running warning and non-TTY `ssh -G` output.
