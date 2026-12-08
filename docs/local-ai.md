# Local AI runtime readiness

Scope is limited to **runtime readiness**: Python (uv), Node.js/npm, SQLite, native Ollama, and localhost configuration. No models, agents, frameworks or application code are installed.

| Component | Installed by | Check |
|---|---|---|
| Python + isolated envs | `uv` (core) and `uv python install` | `uv --version`; validate creates a throwaway venv |
| Node.js + npm | `node` formula (even major = LTS line) | `node --version` |
| SQLite | system `sqlite3` (or Homebrew `sqlite`) | `sqlite3 :memory: 'select 1'` |
| Ollama | cask `ollama-app` (official macOS app incl. CLI) — `ai-developer`, `devops-ai` | `ollama --version` |

## Python environments (never install packages globally)

```bash
mkdir demo && cd demo
uv venv                      # isolated .venv
source .venv/bin/activate
uv pip install <package>     # stays inside .venv
deactivate
```

Use `uv run` / `uv init` per project. Do not use `sudo pip` or global `npm -g` for project dependencies.

## Ollama

- Start: open the Ollama app (menu-bar) or run `ollama serve`. The API listens on `127.0.0.1:11434` only (localhost).
- Check: `curl http://127.0.0.1:11434/api/version`
- Models are **not** downloaded by this repository. When *you* decide, e.g. `ollama pull <model-name>` — models are multi-GB; check disk space first (`./bootstrap.sh --audit` shows storage).
- Do not set `OLLAMA_HOST=0.0.0.0` unless you intentionally expose the API to your network.

Validation (`./bootstrap.sh --validate`) reports the API as SKIP when the server is not running, and PASS when it answers. `./bootstrap.sh --validate --start-ollama` starts a temporary server bound to `127.0.0.1`, checks it, stops it again and never pulls a model. If the API is already running it is left running. Ollama creates its own `~/.ollama` folder (including its own key pair and an empty `models` folder) the first time it runs; this is Ollama's behaviour, not this repository's.

## Version policy

- **Node.js:** the Homebrew `node` formula follows the newest release line. Even major versions are LTS lines; validation reports `WARN` for an odd (Current) major and keeps your installation. When Homebrew's `node` moves to a non-LTS line, switch the manifest to a versioned LTS formula (see [compatibility.md](compatibility.md)).
- **Python:** `uv python install` selects the newest stable CPython; prereleases are never selected by default. Validation checks that the uv-managed interpreter is a final release.

Links: <https://docs.astral.sh/uv/> · <https://ollama.com/> · <https://nodejs.org/en/about/previous-releases>
