# Contributing

Scope: macOS **workstation setup only** — no application code, agents, containers/IaC/cloud CLIs, or employer-specific content.

## Rules

- Bash 3.2 compatible (`/bin/bash`); no associative arrays, `mapfile`, `${x,,}`.
- Never add root/sudo, upgrades of existing packages, or silent configuration changes. New changes need a consent kind and a backup.
- Dry-run and audit stay read-only.
- No personal data or machine-specific paths; use placeholders like `you@example.com`, `<REPOSITORY_URL>`.
- New packages: verify identifiers (`brew info`, <https://formulae.brew.sh>), add `# cmd=` metadata, update `docs/profiles.md`.
- Add Bats tests for new behaviour; keep mocks in `tests/helpers/sandbox.bash`.

## How to…

- **Add a supported tool:** verify the identifier (`brew info <name>`, <https://formulae.brew.sh>); add one line to the right `brewfiles/*.Brewfile` with `# cmd=<binary> [app=<App.app>]`; add a smoke test in `scripts/validate.sh`; update `docs/profiles.md` and the README tables; update the package-count deltas in `tests/acceptance.bats`.
- **Modify a profile:** edit `config/profiles/<name>.conf` (`PROFILE_BREWFILES`, `PROFILE_EXTENSIONS`). Manifests are the single source of truth; never hardcode package names in scripts.
- **Add tests:** put them in the matching `tests/*.bats`; use `tests/helpers/sandbox.bash` (isolated HOME, fake `brew`, `PATH` limited to system directories). Never call real `brew`, `sudo` or `defaults write` from tests.
- **Validate locally:** run the two commands below, then `./bootstrap.sh --profile student --dry-run`.
- **Report a defect:** open an issue with the macOS version, chip, command, exit code and the redacted tail of `.state/logs/run.log` (check it for personal paths first).
- **Report a security problem:** privately, see [SECURITY.md](SECURITY.md).
- **Propose an improvement:** open an issue first for anything that changes scope, consent or privileged behaviour.

## Checks

```bash
bats tests
shellcheck -x -S warning bootstrap.sh lib/*.sh scripts/*.sh tests/helpers/*.bash
```

Update `CHANGELOG.md`. Do not commit `.state/`.
