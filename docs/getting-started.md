# Getting started (clean Mac, no prior tools)

Everything here works with what ships on macOS. Legend: 🔐 needs administrator password · 🖱 manual GUI step · 🔑 authentication.

```mermaid
flowchart LR
  A[Open Terminal] --> B[Install Command Line Tools 🔐🖱]
  B --> C[Verify git]
  C --> D[Clone or download repo]
  D --> E[--audit]
  E --> F[--dry-run]
  F --> G[--apply 🔐]
  G --> H[--validate]
  H --> I[Optional: gh / Copilot auth 🔑]
```

## 1. Open Terminal

Press `Command + Space` (Spotlight), type `Terminal`, press `Return`. A window with a prompt (`%`) appears.

## 2. How to run commands

Type or paste a command and press `Return`. Lines starting with `#` are comments. Never paste commands you do not understand. Press `Control + C` to stop a running command. Text in `<ANGLE_BRACKETS>` is a placeholder you must replace.

## 3. Install Command Line Tools (includes Git) 🔐🖱

```bash
xcode-select --install
```

A dialog appears; click **Install**, accept the licence, wait. This is Apple's supported method. (Full Xcode is **not** required.)

## 4. Verify Git

```bash
git --version
```

Expected: `git version 2.x ...`.

## 5. Get the repository

Requirements before you continue: an administrator account, an internet connection and at least 10 GB of free disk space (`./bootstrap.sh --apply` stops with exit code 5 if there is less).

**Option A: Git clone.** Replace the placeholder with the real URL once published):

```bash
mkdir -p ~/Developer && cd ~/Developer
git clone <REPOSITORY_URL> macos-devops-workstation
cd macos-devops-workstation
```

**Option B: ZIP download (no Git, no GitHub account).** On the repository's GitHub page choose **Code → Download ZIP**, double-click the ZIP in Finder, then:

```bash
cd ~/Downloads/macos-devops-workstation-main     # folder name may differ
chmod +x bootstrap.sh scripts/*.sh               # ZIP extraction may drop execute bits
```

Tip: running `./bootstrap.sh` with no arguments in a terminal opens a menu (student, developer, devops, AI, DevOps + AI, audit, validate, resume). Choosing a profile only shows the preview; nothing is installed until you answer `y` to the apply question and the approval prompts.

## 6. Audit (read-only)

```bash
./bootstrap.sh --audit
```

Shows what is installed, missing, incompatible, unknown or needs manual action, plus macOS security settings. Changes nothing.

## 7. Preview a profile

```bash
./bootstrap.sh --profile student --dry-run      # or developer | devops | ai-developer | devops-ai
```

## 8. Apply 🔐

```bash
./bootstrap.sh --profile student --apply
```

You are asked to approve package installs. If Homebrew is missing, its **official installer** runs in your terminal and asks for your Mac password (the scripts never see it). Existing tools are kept; nothing is upgraded.

If the Homebrew PATH line is missing from your shell startup, you are asked separately before a managed block is added to `~/.zprofile`.

## 9. Validate

```bash
./bootstrap.sh --validate
```

After provisioning, reload your shell so PATH changes apply: `exec zsh -l` (or `source ~/.zprofile`). For an independent check, open a **new Terminal.app window** and run the validation again; a fresh login shell must find every tool.

PASS/FAIL/WARN results come from actually running each tool; `SKIP` means not applicable or not set up yet. Add `--start-ollama` to check the Ollama API with a temporary localhost-only server that is stopped again afterwards. `NOT TESTED` marks things that need external resources (e.g. a remote SSH server).

## 10. Optional follow-ups (each asks first)

```bash
./bootstrap.sh --configure settings --apply   # review macOS settings, one by one
./bootstrap.sh --configure git --apply        # commit identity, Keychain helper, gh login
./bootstrap.sh --configure ssh --apply        # ~/.ssh permissions, optional new key
```

## Installing the tools manually (verified official sources)

| Tool | Command | Notes |
|---|---|---|
| Homebrew | `/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"` | 🔐 asks for password. <https://brew.sh> |
| GitHub CLI | `brew install gh` | <https://cli.github.com> |
| Copilot CLI (standalone) | `brew install --cask copilot-cli` or `curl -fsSL https://gh.io/copilot-install \| bash` | needs a Copilot licence to *use*; [docs](https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/install-copilot-cli) |

### Authentication is separate 🔑

- **GitHub CLI:** `gh auth login` → follow the browser/device prompts. Check with `gh auth status`.
- **Copilot CLI:** run `copilot`, then type `/login`. Independent of `gh` login. Requires an active Copilot subscription (or eligible org access).

Neither is needed to run this repository's scripts. See [git-github.md](git-github.md).

## If something goes wrong

[troubleshooting.md](troubleshooting.md). Logs: `.state/logs/run.log` (redacted). Resume with `./bootstrap.sh --resume`.
