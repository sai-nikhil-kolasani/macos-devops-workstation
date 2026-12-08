# AGENTS.md

This repository provisions macOS workstations. Keep it generic and publishable.

- Entry point: `./bootstrap.sh`. Logic in `lib/` and `scripts/`; manifests in `brewfiles/` and `config/profiles/`.
- Bash 3.2 only. Run `bats tests` and `shellcheck -x -S warning bootstrap.sh lib/*.sh scripts/*.sh tests/helpers/*.bash` after changes.
- Never add: personal data, absolute home paths, credentials, containers/IaC/cloud CLIs, application or agent code.
- Never make workstation changes without a consent prompt; dry-run/audit must stay read-only; no sudo, no auto-upgrades, no model downloads.
- Do not commit, push, or publish unless the maintainer explicitly asks. `.state/` is runtime-only and git-ignored.
- Docs must be usable without Copilot.
