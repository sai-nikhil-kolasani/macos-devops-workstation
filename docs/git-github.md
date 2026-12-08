# Git, GitHub CLI, Copilot CLI, and SSH identities

Different things that are easy to confuse:

| Thing | What it is | Needs account? | Configured by |
|---|---|---|---|
| **Git** | local version control | no | `git --version` (Command Line Tools) |
| **Commit identity** | name/email written into commits | no | `git config user.name/user.email` |
| **GitHub CLI (`gh`)** | talks to the GitHub service (repos, PRs, auth) | GitHub account | `gh auth login` |
| **Copilot CLI (`copilot`)** | AI assistant in the terminal | Copilot licence | `copilot` → `/login` |
| **SSH key** | proves who you are to servers / GitHub over SSH | key registered on the service | `ssh-keygen`, [ssh.md](ssh.md) |

Copilot is optional and never required for this repository.

```mermaid
flowchart TD
  G[git] --> I[commit identity: name + email]
  G --> T{Transport to GitHub}
  T -->|HTTPS| H[gh auth login or Keychain credential helper]
  T -->|SSH| K[SSH key registered on GitHub]
  C[copilot CLI] -.separate login.-> L[/login]
```

## Guided setup

```bash
./bootstrap.sh --configure git            # preview
./bootstrap.sh --configure git --apply    # interactive; every write asks first
```

It never overwrites an existing global identity, never uploads SSH keys, never authenticates extra accounts.

## Manual equivalents (placeholders only)

```bash
git config --global user.name  "Your Name"
git config --global user.email "you@example.com"
git config --global init.defaultBranch main
git config --global credential.helper osxkeychain   # HTTPS passwords/tokens in Keychain
gh auth setup-git                                     # alternative: let gh supply its own token to git over HTTPS
gh auth login            # choose GitHub.com, HTTPS or SSH
gh auth status
```

Basic Git: `git init` · `git status` · `git add <file>` · `git commit -m "message"` · `git log --oneline` · `git switch -c <branch>` · `git remote -v`.

## Several GitHub accounts (e.g. personal and work)

Keep identities isolated by directory:

```ini
# ~/.gitconfig
[includeIf "gitdir:~/Developer/personal/"]
    path = ~/.gitconfig-personal
[includeIf "gitdir:~/Developer/work/"]
    path = ~/.gitconfig-work
```

```ini
# ~/.gitconfig-work
[user]
    name = Your Name
    email = you@work.example.com
```

GitHub CLI can hold several accounts side by side: run `gh auth login` for each, list them with `gh auth status`, and choose the active one with `gh auth switch`. Copilot CLI keeps its own login (`/login` inside `copilot`), so it can legitimately use a different account than `gh`; the validation report treats that as an intentional separate-account setup. Keep each account's use to its own purpose and never use an employer or organization account for personal repositories (or the reverse).

For SSH, use one key per account and host aliases in `~/.ssh/config` (`Host github-work` + `IdentityFile ~/.ssh/id_ed25519_work` + `IdentitiesOnly yes`), then clone with `git@github-work:ORG/REPO.git`. `gh auth login` can hold several accounts and `gh auth switch` selects one — add only accounts you intend to use on this Mac.

Per-repository identity: run `git config user.email "you@example.com"` *inside* that repository (no `--global`).

## Links

[gh manual](https://cli.github.com/manual/) · [Copilot CLI install](https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/install-copilot-cli) · [Git docs](https://git-scm.com/doc) · [GitHub SSH docs](https://docs.github.com/en/authentication/connecting-to-github-with-ssh)
