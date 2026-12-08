# Troubleshooting, recovery and validation

Logs: `.state/logs/run.log` (secrets redacted). Checkpoint: `.state/checkpoint`. Backups of files we changed: `.state/backups/`. All git-ignored.

| Problem | Cause / fix |
|---|---|
| Exit 5, "Command Line Tools missing" | run `xcode-select --install`, finish dialog, then `./bootstrap.sh --resume` |
| Exit 4 "declined" | no approval given (or no terminal). Re-run interactively, or `--approve-packages` for packages only |
| Exit 3 | not macOS |
| Exit 5 "Only N GB free" | free disk space (System Settings → General → Storage), then `./bootstrap.sh --resume` |
| Run interrupted (Ctrl+C, closed window) | safe: `./bootstrap.sh --resume` continues after the last finished stage |
| Stage `python` or `extensions` failed with exit 1 | a package did not install (for example no network); fix it, then `./bootstrap.sh --resume` |
| `brew: command not found` after install | open a new Terminal, or run the `eval "$(/opt/homebrew/bin/brew shellenv)"` line (Intel: `/usr/local/bin/brew`) |
| Homebrew installer fails | read its message; it needs an administrator account and network; rerun `--apply` |
| `brew bundle` failed | network/transient errors are retried 3 times; rerun `./bootstrap.sh --resume` |
| `code: command not found` | Homebrew cask adds it; otherwise VS Code → `Command + Shift + P` → *Shell Command: Install 'code' command in PATH* |
| macOS blocks an app ("cannot verify") | System Settings → Privacy & Security → *Open Anyway* for that app only; never disable Gatekeeper |
| Ollama API SKIP | start the Ollama app or `ollama serve` |
| `Permission denied` running scripts | `chmod +x bootstrap.sh scripts/*.sh` (ZIP downloads) |

Recovery philosophy: stages are idempotent. Re-running is always safe; nothing is rolled back automatically and unrelated software/config is never touched. To undo a managed shell block, delete the lines between `# >>> macos-devops-workstation (managed) >>>` and `# <<< ... <<<`; originals are in `.state/backups/`. Uninstall a package with `brew uninstall <name>` / `brew uninstall --cask <app>`.

Validation:

```bash
./bootstrap.sh --validate            # actually runs each tool
./bootstrap.sh --report              # sanitized Markdown/JSON in .state/reports
bats tests                           # repository test-suite
```
