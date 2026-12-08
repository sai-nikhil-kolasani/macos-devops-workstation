# SSH and remote connectivity

macOS includes OpenSSH (`ssh`, `scp`, `sftp`, `ssh-keygen`, `ssh-agent`). Check readiness: `./bootstrap.sh --audit` and `./bootstrap.sh --configure ssh` (preview). The scripts never read private keys, never upload keys, never connect to remote hosts, and never enable macOS Remote Login.

**Status: external connectivity is NOT TESTED** — no authorized server was available to the maintainers.

## Keys

```bash
ssh-keygen -t ed25519 -C "your-label"        # asks for a passphrase: use one
ssh-add --apple-use-keychain ~/.ssh/id_ed25519
pbcopy < ~/.ssh/id_ed25519.pub               # copies the PUBLIC key only
chmod 700 ~/.ssh; chmod 600 ~/.ssh/config
```

Never share the file without `.pub`. Add the public key to a server's `~/.ssh/authorized_keys` (`ssh-copy-id user@server.example.com`) or to GitHub (Settings → SSH keys).

## Generic examples

```bash
ssh user@server.example.com                      # connect
ssh -i ~/.ssh/id_ed25519 -p 2222 user@server.example.com
scp ./file.txt user@server.example.com:/tmp/     # copy up
scp user@server.example.com:/var/log/app.log .   # copy down
sftp user@server.example.com                     # interactive file transfer
ssh -L 8080:localhost:80 user@server.example.com # local tunnel -> http://localhost:8080
ssh -N -D 1080 user@server.example.com           # SOCKS proxy
```

Alias in `~/.ssh/config`:

```sshconfig
Host myserver
  HostName server.example.com
  User user
  Port 22
  IdentityFile ~/.ssh/id_ed25519
  IdentitiesOnly yes
  AddKeysToAgent yes
  UseKeychain yes
```

Then `ssh myserver`, `scp file myserver:/tmp/`.

## VS Code Remote SSH

Install extension `ms-vscode-remote.remote-ssh` (developer+ profiles). `Command + Shift + P` → **Remote-SSH: Connect to Host…** and choose an alias from `~/.ssh/config`. It needs an SSH server you are authorized to use; VS Code installs its helper on that server.

## Troubleshooting

| Symptom | Try |
|---|---|
| `Permission denied (publickey)` | `ssh -v myserver`; key loaded? `ssh-add -l`; public key on server? |
| `Bad owner or permissions` | `chmod 700 ~/.ssh; chmod 600 ~/.ssh/config ~/.ssh/id_*` (not `.pub`) |
| `Connection refused/timed out` | wrong host/port, server down, or firewall |
| `Host key verification failed` | server changed; verify out-of-band before editing `~/.ssh/known_hosts` |
| Passphrase asked every time | `ssh-add --apple-use-keychain` and `UseKeychain yes` |
| Parse error | `ssh -G localhost` shows config errors without connecting |

Do not enable *System Settings → General → Sharing → Remote Login* unless you want others to SSH **into** this Mac. Links: [OpenSSH manual](https://www.openssh.com/manual.html).
