# macOS for Windows users

## Concepts side by side

| Windows | macOS | Notes |
|---|---|---|
| File Explorer | **Finder** | `Command + Shift + G` = "Go to folder"; `Command + Shift + .` toggles hidden files |
| CMD / PowerShell | **Terminal** (Zsh) | PowerShell 7 can be installed (devops profiles) |
| `C:\Users\you` | `/Users/<username>` = `~` | your home directory |
| `C:\` drive letters | one tree rooted at `/` | external drives appear under `/Volumes` |
| Control Panel / Settings | **System Settings** | |
| Task Manager | **Activity Monitor** | `Command + Option + Esc` = Force Quit |
| `winget` / Chocolatey | **Homebrew** (`brew`) | |
| PATH (`;` separated) | PATH (`:` separated) | |
| `.exe` installers | `.app` bundles in `/Applications`, `.pkg` installers | drag-and-drop or Homebrew casks |
| Registry | per-app plist files (`defaults`) | |

## Keys

| Mac key | Windows analogue |
|---|---|
| `Command` ⌘ | usually `Ctrl` (copy/paste/save) |
| `Option` ⌥ | `Alt` |
| `Control` ⌃ | `Ctrl` (mainly in Terminal: `Control + C` stops a command) |
| `Shift` ⇧ | `Shift` |

Essentials: `Command + C/V/X/Z/S/A/F`, `Command + Q` quit app, `Command + W` close window, `Command + Tab` switch apps, `Command + Space` Spotlight, `Command + T` new Terminal tab, `Control + A / E` start/end of line in Terminal, `Control + R` search history.

## Filesystem

`~` home · `~/Desktop`, `~/Documents`, `~/Downloads` · `~/Library` (app data, hidden) · dotfiles like `~/.zshrc`, `~/.ssh`, `~/.gitconfig` are hidden by default. Paths are case-insensitive but case-preserving by default. Use `/` not `\`.

```bash
pwd; ls -la; cd ~/Documents; open .     # 'open .' shows the folder in Finder
```

## Shells

- **Zsh** is the default interactive shell. Startup files: `~/.zprofile` (login: PATH setup) and `~/.zshrc` (interactive).
- **Bash** 3.2 is also built in (old, but stable; this repository targets it).
- **PowerShell 7** (`pwsh`) is optional and different from Windows PowerShell 5.1.

## PATH and environment variables

```bash
echo $PATH | tr ':' '\n'      # list search directories
which git; type -a python3     # what will run
export NAME=value              # this session only
```

Persistent changes go in `~/.zprofile` / `~/.zshrc`. This repository edits only a clearly marked managed block, and only with approval.

## Homebrew cheat sheet

```bash
brew search <name>      brew info <name>
brew install <formula>  brew install --cask <app>
brew list               brew outdated
brew upgrade <name>     # explicit upgrade (this repo never upgrades for you)
brew uninstall <name>   brew uninstall --cask <app>
```

Official docs: <https://docs.brew.sh>. More: [Apple Terminal guide](https://support.apple.com/guide/terminal/welcome/mac), [Mac keyboard shortcuts](https://support.apple.com/en-us/102650).
