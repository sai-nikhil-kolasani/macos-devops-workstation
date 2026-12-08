# Compatibility and verification status

Three levels are kept apart: **intended** (designed for), **simulated** (exercised with mocks or fixtures), **verified** (actually run on real hardware).

| Area | Intended | Simulated | Verified on real hardware |
|---|---|---|---|
| Apple Silicon (arm64), one recent macOS release | yes | yes | **yes**: one maintainer workstation (audit, apply, repeat apply, validate) |
| Intel Macs (Homebrew prefix `/usr/local`) | where practical | prefix selection only | **no** |
| macOS 13 and later (documented minimum) | yes | unsupported-OS and old-version handling | **no**, other macOS versions untested |
| Clean (factory-fresh) Mac | yes; bootstrap uses only stock tools | fresh-machine fixtures with a fake toolchain | **no** |
| External SSH connectivity | yes | no | **NOT TESTED** (no authorized server) |
| Copilot CLI login | manual, optional | no | not exercised by the suite (an existing install is only checked for its executable and a recorded login) |
| GitHub CLI login | manual, optional | no | exercised once manually on the maintainer workstation |
| Interrupt (Ctrl+C) during a stage | handler prints resume guidance | no | **no** |

## Version policy

- **Node.js** is installed from Homebrew's `node` formula. Support status is never inferred from version parity: validation reads the official schedule (<https://github.com/nodejs/Release/blob/main/schedule.json>, see also <https://nodejs.org/en/about/previous-releases>) and compares today's date with each release's `lts`, `maintenance` and `end` dates, which also covers the single-release-per-year model from Node.js 27. PASS only for Active/Maintenance LTS; Current is WARN, end-of-life is FAIL, and if the schedule cannot be fetched (offline, `WS_OFFLINE=1`, unlisted version) the result is WARN "could not be verified", never PASS. If Homebrew's `node` ever moves to a Current major, validation warns and existing installs are preserved; maintainers should then pin a versioned LTS formula (`node@<LTS-major>`, which is keg-only and needs `brew link`) in `brewfiles/core.Brewfile` and update tests.
- **Python** comes from `uv python install`, which selects the newest stable CPython (no prereleases by default). End-of-life dates: <https://devguide.python.org/versions/>. The system Python is never used or replaced; a uv-managed interpreter is checked to be a final release.
- Packages are never upgraded or downgraded automatically.
- Native arm64 binaries are verified on Apple Silicon (`file` check for node, uv, gh, rg).

## Test layers

1. **Static** (`tests/static.bats`): syntax, ShellCheck, Bash 3.2 compatibility, privacy and scope hygiene, LICENSE, CI pinning.
2. **Mocked** (`tests/engine.bats`, `tests/safety.bats`, `tests/acceptance.bats`): fake `brew`, `code`, `uv`, `curl`, `defaults`, `sudo`, `xcode-select` in a temporary HOME. All five profiles, failures, retries, resume, disk space, spaces in paths, interactive menu. No real installs.
3. **Local integration**: audit and dry-run on a real Mac (read-only).
4. **Real workstation validation**: `./bootstrap.sh --validate` executes installed tools. Maintainers' results stay in local git-ignored reports.
5. **Untested external integrations**: remote SSH, Copilot licence, model downloads.

CI (`.github/workflows/ci.yml`) runs layers 1 and 2 on hosted Apple Silicon runners. It has not been triggered by the maintainers.

## Lifecycle checks, SQLite, PowerShell

- **Python**: the uv-managed interpreter must be a `final` release and is checked against the official release cycle data at <https://peps.python.org/api/release-cycle.json> (same data as <https://devguide.python.org/versions/>): `bugfix`/`security` PASS, `end-of-life` FAIL, unverifiable WARN. Apple's system `python3` is reported by the audit only and never modified.
- **SQLite / PowerShell**: reported as bare versions (`sqlite_version()`, `$PSVersionTable.PSVersion`) without build hashes or paths.
- **dotnet**: if present, it is a Homebrew dependency of the `powershell` cask, not an explicit entry in any Brewfile (`brew info dotnet` shows "Installed as dependency"). It is left untouched.
- Lifecycle lookups are read-only HTTPS GETs of public JSON (5 s timeout); set `WS_OFFLINE=1` to skip them.
