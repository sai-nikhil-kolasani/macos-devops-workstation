# Profiles and tools

| Tool | Why it is included | student | developer | devops | ai-developer | devops-ai |
|---|---|:-:|:-:|:-:|:-:|:-:|
| Xcode Command Line Tools | compilers, system Git (manual, Apple installer) | ✓ | ✓ | ✓ | ✓ | ✓ |
| Homebrew | package manager | ✓ | ✓ | ✓ | ✓ | ✓ |
| Git, GitHub CLI | version control, GitHub from terminal | ✓ | ✓ | ✓ | ✓ | ✓ |
| VS Code | editor | ✓ | ✓ | ✓ | ✓ | ✓ |
| uv (+ managed Python) | fast, isolated Python environments | ✓ | ✓ | ✓ | ✓ | ✓ |
| Node.js LTS + npm | JavaScript tooling | ✓ | ✓ | ✓ | ✓ | ✓ |
| jq, wget, tree, ripgrep, fzf, bat | everyday CLI utilities | ✓ | ✓ | ✓ | ✓ | ✓ |
| SQLite | local database | ✓ | ✓ | ✓ | ✓ | ✓ |
| PowerShell 7, ShellCheck, Bats | scripting & shell testing | | | ✓ | | ✓ |
| Ollama (native app) | local LLM runtime | | | | ✓ | ✓ |
| Copilot CLI / extension | optional AI assistant | opt | opt | opt | opt | opt |

VS Code extensions: Python + YAML (all); + Pylance, Ruff, GitHub Actions, Remote SSH (developer and up); + PowerShell (devops, devops-ai); GitHub Copilot Chat only with `--with-copilot-ext` (licence required).

Declarative manifests: `brewfiles/*.Brewfile`; profiles: `config/profiles/*.conf`. Each Brewfile line carries `# cmd=<binary> app=<App>` so already-working installs (even from another source) are detected and **preserved**; only missing items are passed to `brew bundle --no-upgrade`.

Installing/updating/uninstalling later: see the Homebrew cheat sheet in [macos-for-windows-users.md](macos-for-windows-users.md). Upgrades are always your explicit choice.

Not included by design: containers, orchestration, IaC, cloud CLIs, application frameworks, Rosetta, full Xcode.
