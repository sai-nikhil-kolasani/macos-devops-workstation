# macos-devops-workstation

A safe, reusable, **workstation-only** provisioning toolkit for macOS. Pick an installation profile, preview exactly what will happen, approve it, and get a consistent developer, DevOps or local-AI-runtime environment.

It installs tools. It contains no application code, agents, dashboards or business logic, and it does not need a GitHub account, Copilot or any paid subscription to run.

## Who it is for

- **Students and first-time Mac users** (coming from Windows or nothing at all).
- **Software developers** who want Git, GitHub CLI, VS Code, Python (uv) and Node.js LTS ready.
- **DevOps engineers** who also need PowerShell 7, ShellCheck and Bats.
- **AI developers** who need a native local runtime (Ollama) without any models or frameworks being installed.

## Key features

- One entry point: `bootstrap.sh` (works with the stock macOS Bash 3.2; nothing else is needed to start).
- Five profiles built from declarative Homebrew Brewfiles; existing working tools are detected and **preserved**, never upgraded or replaced.
- Read-only `--audit` and `--dry-run`; every change needs explicit approval, and non-interactive runs default to *no*.
- Interactive menu when started without arguments; all flags remain scriptable.
- Idempotent stages, checkpoints, bounded retries and `--resume`; failed runs never report success.
- Real smoke tests (`--validate`) that execute the installed tools; results are `PASS`, `FAIL`, `WARN`, `SKIP` or `NOT TESTED`.
- Redacted local logs and reports (`.state/`, git-ignored); backups before any file edit.

## Quick start

Full beginner walkthrough with explanations: [docs/getting-started.md](docs/getting-started.md).
Legend: 🔐 asks for your Mac password · 🖱 needs a click in a dialog · 🔑 authentication.

### Option A: Git clone

1. Open **Terminal**: press `Command + Space`, type `Terminal`, press `Return`.
2. 🔐🖱 Install Apple's Command Line Tools (this provides Git). Click **Install** in the dialog and wait:
   ```bash
   xcode-select --install
   ```
3. Verify Git: `git --version`
4. Create a folder and clone (replace the placeholder with the published repository URL):
   ```bash
   mkdir -p ~/Developer && cd ~/Developer
   git clone <REPOSITORY_URL> macos-devops-workstation
   cd macos-devops-workstation
   ```
5. Audit (read-only): `./bootstrap.sh --audit`
6. Preview a profile: `./bootstrap.sh --profile student --dry-run`
7. 🔐 Apply (asks before installing; Homebrew's official installer asks for your password itself): `./bootstrap.sh --profile student --apply`
8. Reload your shell (`exec zsh -l` or `source ~/.zprofile`), then validate: `./bootstrap.sh --validate`
9. Independent check: open a **new Terminal.app window** (a fresh login shell, not an IDE terminal) and run `./bootstrap.sh --validate` again to confirm every tool is found without any session state

Prefer menus? Run `./bootstrap.sh` with no arguments.

### Option B: ZIP download (no Git needed)

1. On the repository's GitHub page choose **Code → Download ZIP** (no GitHub account needed for a public repository).
2. Double-click the ZIP in Finder to extract it, then open **Terminal** (`Command + Space`, `Terminal`).
3. Go to the folder (the name may differ) and restore execute permissions that ZIP extraction can drop:
   ```bash
   cd ~/Downloads/macos-devops-workstation-main
   chmod +x bootstrap.sh scripts/*.sh
   ```
4. Continue with steps 5 to 8 above.

If anything stops, fix the cause and run `./bootstrap.sh --resume`.

## Supported platforms and prerequisites

| Item | Requirement |
|---|---|
| macOS | 13 or newer intended (see [compatibility](docs/compatibility.md) for what was actually verified) |
| Hardware | Apple Silicon primary; Intel supported where practical |
| Disk | at least 10 GB free for a full profile (apply is blocked below this) |
| Account | an administrator account (Homebrew's installer needs it) |
| Network | HTTPS access to github.com, raw.githubusercontent.com and Homebrew's package servers |
| Required | Xcode Command Line Tools (Apple installer; includes Git) |
| Optional | GitHub account (for `gh` login), Copilot subscription (for Copilot CLI), SSH server (for remote practice) |

## Profiles

| Tool | student | developer | devops | ai-developer | devops-ai |
|---|:-:|:-:|:-:|:-:|:-:|
| Xcode CLT, Homebrew, Git, GitHub CLI, VS Code | ✓ | ✓ | ✓ | ✓ | ✓ |
| uv (+ managed Python), Node.js LTS + npm | ✓ | ✓ | ✓ | ✓ | ✓ |
| jq, wget, tree, ripgrep, fzf, bat, SQLite | ✓ | ✓ | ✓ | ✓ | ✓ |
| VS Code: Python, YAML | ✓ | ✓ | ✓ | ✓ | ✓ |
| VS Code: Pylance, Ruff, GitHub Actions, Remote SSH | | ✓ | ✓ | ✓ | ✓ |
| VS Code: PowerShell | | | ✓ | | ✓ |
| PowerShell 7, ShellCheck, Bats | | | ✓ | | ✓ |
| Ollama (native app, no models) | | | | ✓ | ✓ |
| GitHub Copilot CLI / extension | opt | opt | opt | opt | opt |

Details and rationale: [docs/profiles.md](docs/profiles.md).

## Tool inventory and purpose

| Tool | Why it is included |
|---|---|
| Xcode Command Line Tools | compilers and Apple's Git; the clean-machine starting point |
| Homebrew | the macOS package manager used for everything else |
| Git, GitHub CLI | version control and GitHub from the terminal |
| Visual Studio Code | editor, with only profile-relevant extensions |
| uv | fast Python manager and isolated virtual environments |
| Node.js LTS, npm | JavaScript tooling |
| jq, wget, tree, ripgrep, fzf, bat | everyday command-line utilities |
| SQLite | local database engine |
| PowerShell 7, ShellCheck, Bats | scripting and shell testing (DevOps) |
| Ollama | native local LLM runtime (AI); models are never downloaded by this repository |
| SSH, SCP, SFTP | built into macOS; readiness checked, keys only generated with consent |
| GitHub Copilot CLI | optional; an existing standalone install is preserved |

## Architecture

```mermaid
flowchart TD
  U[User] --> B[bootstrap.sh]
  B -->|menu or flags| A[scripts/audit.sh read-only]
  B --> P[scripts/provision.sh]
  B --> V[scripts/validate.sh]
  B --> C[scripts/configure-*.sh settings / git / ssh]
  B --> R[scripts/report.sh]
  P --> L[lib/common.sh consent, retry, redaction, backups, checkpoints]
  P --> M[config/profiles + brewfiles = source of truth]
  P --> S[.state: logs, reports, backups, checkpoint]
```

Stages run in dependency order: `clt → homebrew → shellenv → packages → python → extensions`. More in [docs/architecture.md](docs/architecture.md).

## Repository structure

```text
bootstrap.sh          single entry point
lib/                  shared safety primitives, macOS settings catalogue
scripts/              audit, provision, validate, configure-{settings,git,ssh}, report
brewfiles/            declarative package manifests (core, devops, ai, copilot)
config/profiles/      one .conf per profile (which Brewfiles and extensions)
docs/                 guides (start with getting-started.md)
tests/                Bats suites and the mock sandbox helper
.github/              CI definitions (not triggered), contributor instructions
.state/               runtime output (git-ignored, created on demand)
```

## Installation workflow and commands

```text
./bootstrap.sh                                 # interactive menu (terminals only)
./bootstrap.sh --help
./bootstrap.sh --audit                         # read-only
./bootstrap.sh --profile NAME --dry-run        # preview, changes nothing
./bootstrap.sh --profile NAME --apply          # install (prompts for approval)
./bootstrap.sh --validate                      # run real smoke tests
./bootstrap.sh --validate --start-ollama       # also check the Ollama API with a temporary localhost-only server
./bootstrap.sh --resume                        # continue after a failure or interruption
./bootstrap.sh --configure settings|git|ssh    # preview; add --apply to allow approved changes
./bootstrap.sh --report                        # sanitized local reports in .state/reports
```

Exit codes: `0` ok · `1` failure · `2` usage · `3` unsupported platform · `4` declined · `5` blocked (manual step or disk space).

Audit and dry-run install nothing and change no settings. `--audit` writes one local snapshot, `.state/reports/audit.json`; `--dry-run` writes nothing.

## Configuration

- **Profiles:** `config/profiles/<name>.conf` lists Brewfiles and VS Code extensions. Brewfile lines carry `# cmd=<binary> app=<App.app>` so existing installs are preserved.
- **Approvals:** `--approve-packages`, `--approve-shell`, `--approve-auth` each pre-approve only their own category. macOS settings, Git identity and SSH keys are always asked individually.
- **Optional Copilot:** `--with-copilot-cli`, `--with-copilot-ext`.
- **Output:** set `NO_COLOR=1` to disable colors (also automatic when output is not a terminal).

## Validation and troubleshooting

`./bootstrap.sh --validate` executes each tool (Git temp repository, SQLite temp database, uv virtual environment, Node, PowerShell, VS Code CLI, SSH client, ...). External resources (a remote SSH server) are reported `NOT TESTED`. Problems and recovery: [docs/troubleshooting.md](docs/troubleshooting.md).

## Security and privacy design

- No `sudo` and no root in the scripts; Homebrew is never run as root. Password prompts come only from Apple or Homebrew installers.
- SIP, Gatekeeper, FileVault and the firewall are never disabled or changed.
- Consent is per category; the default is *no*. Dry-run is read-only. Files are backed up before edits.
- Secrets are never read or stored: sensitive environment variables are detected by name only, private keys are never read, logs pass through redaction.
- Runtime output stays in git-ignored `.state/`.

Policy and reporting: [SECURITY.md](SECURITY.md).

## Maintenance and updates

This repository never upgrades packages on its own. Update tools yourself with `brew update && brew upgrade <name>` (see [docs/macos-for-windows-users.md](docs/macos-for-windows-users.md)). Version policy (Node.js LTS, stable Python) is in [docs/compatibility.md](docs/compatibility.md).

## Known limitations

- Clean-machine installation, Intel Macs and other macOS versions are **not verified**; see [docs/compatibility.md](docs/compatibility.md).
- External SSH connectivity is **NOT TESTED** (no authorized test server).
- The Homebrew installer is fetched from its official repository over HTTPS; Homebrew publishes no checksum for it.
- macOS settings are only reviewed and changed one by one with your approval; some cannot be automated and come with manual steps.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) (adding a tool, changing a profile, tests, defect and security reports).

## License

[MIT](LICENSE), Copyright (c) 2026 nikhil-kolasani.
