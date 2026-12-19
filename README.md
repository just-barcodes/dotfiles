# dotfiles

[chezmoi](https://www.chezmoi.io/) repo for an Arch Linux Hyprland desktop
(Hyprland + Quickshell + greetd, Neovim, tmux, zsh, mise), with a reduced
Debian/Ubuntu mode for Coder workspaces and agent VMs.

New machine from bare metal: see [`BOOTSTRAP.md`](BOOTSTRAP.md).

## Install

Pick the one-liner that matches the situation. All three pull this repo to `~/.local/share/chezmoi/` and apply it. On Arch, `chezmoi init` asks once for the machine type (`desktop` or `laptop`); it selects the profile in `.chezmoidata/packages.yaml`. Answer it non-interactively with `--promptChoice "Machine type=laptop"`.

**SSH (preferred — also pulls `dotfiles-private` for secrets/identities; requires an authorized SSH key):**

```bash
sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply git@github.com:just-barcodes/dotfiles.git
```

**HTTPS (no access assumed — public bits only; the private config is silently skipped and `.config/secrets` is left alone until age encryption is configured, see below):**

```bash
sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply https://github.com/just-barcodes/dotfiles.git
```

**HTTPS + extensive apt dev packages (Debian/Ubuntu — adds mise + repo, neovim, db clients, language build deps, network tools, etc. See `apt.extensive` in `.chezmoidata/apt.yaml`):**

```bash
sh -c "$(curl -fsLS get.chezmoi.io)" -- -b "$HOME/.local/bin" init https://github.com/just-barcodes/dotfiles.git \
  && mkdir -p "$HOME/.config/chezmoi" \
  && printf '[data]\n    aptExtensive = true\n' > "$HOME/.config/chezmoi/chezmoi.toml" \
  && "$HOME/.local/bin/chezmoi" apply
```

After install: store the GitHub MCP PAT in the keyring (see below).

### Packages on Arch: core vs optional

`chezmoi apply` only installs `packages.core` from `.chezmoidata/packages.yaml`
(the Hyprland session, audio, a few fonts, and what the scripts themselves
need). Everything else is in `packages.optional` and is never installed
automatically. Bootstrap is therefore two steps: after the first apply and a
reboot into Hyprland, run

```bash
pkgpick            # fzf over packages.optional: TAB marks, Enter installs, ctrl-r removes
pkgpick --drift    # explicitly installed packages that are in neither list
```

`pkgpick` is also in the TUI launcher (`SUPER+ALT+C`), next to `pacsea` for
browsing packages that are not in the list. Removal refuses core packages
and anything a core package depends on, prints a `pacman -Rs --print` dry
run, then hands over to pacman's own prompt.

`chezmoi init` renders `.chezmoi.toml.tmpl`, which clones `git@github.com:just-barcodes/dotfiles-private.git` to `~/.config/chezmoi-private/` and inlines its `chezmoi.toml` (git identities, etc.) into `~/.config/chezmoi/chezmoi.toml`. Re-run `chezmoi init` to pull updates to the private data.

### Syncthing

Optional, per machine. Pick `syncthing`, `syncthingtray` and
`syncthingtray-dolphin` in `pkgpick`, then start the daemon as a user service:

```bash
systemctl --user enable --now syncthing.service
```

The web UI is at <http://localhost:8384>. The managed firewall drops
unsolicited inbound traffic, so local discovery and direct incoming
connections need these rules in `/etc/nftables.d/local.nft` (outbound and
relayed connections work without them):

```
add rule inet filter local_input tcp dport 22000 accept
add rule inet filter local_input udp dport { 22000, 21027 } accept
```

Then run `sudo systemctl reload nftables`. To allow only the tailnet, put
`iifname "tailscale0"` before `tcp`/`udp` and set device addresses by hand,
since local discovery does not work over Tailscale.

## Mise-managed dev tools

`dot_config/mise/config.toml` pins the tools the dotfiles themselves need
(`neovim`, `atuin`, `yazi`, `node`). `.chezmoiscripts/run_onchange_mise_installs.sh.tmpl`
runs `mise install` and `mise upgrade` whenever that file changes. Everything
else lives in `.chezmoidata/mise.yaml` and is picked with `misepick`, which
writes to the unmanaged `~/.config/mise/conf.d/optional.toml`.

Fast-moving tools (notably `neovim`) live in mise rather than apt/pacman so
they stay current on LTS distros. `tree-sitter-cli` is the exception: the
prebuilt binary needs a recent glibc, so Arch installs it from pacman
(`packages.optional`) and the apt extensive flow runs `cargo install`.

## Mise GitHub token — encrypted-at-rest setup

Mise hits the GitHub releases API to resolve version aliases (`stable`, `latest`) and download binaries. Unauthenticated requests are throttled at 60/hr per IP — easy to exhaust during a fresh install or after a `mise upgrade`. With a token, the limit is 5000/hr.

How the token is stored:

- The PAT lives at `dot_config/private_secrets/encrypted_private_github.env` in this repo as an **age-encrypted** shell fragment. The ciphertext is safe to commit and push.
- On `chezmoi apply`, it decrypts to `~/.config/secrets/github.env` with mode `0600` using the age key at `~/.config/sops/age/keys.txt`.
- The `mise()` wrapper in `~/.zshrc` (and `run_onchange_mise_installs.sh.tmpl`) injects `$MISE_GITHUB_TOKEN` only when `mise` runs — first from gnome-keyring (`secret-tool lookup service mise-github`), falling back to `~/.config/secrets/github.env` — so unrelated child processes never inherit it. Mise reads it from its process env at API-call time (not from its `[env]` table — that table only forwards env to child processes mise launches, not to mise itself).
- The variable is deliberately `MISE_GITHUB_TOKEN`, not `GITHUB_TOKEN`: mise checks it first, and gh ignores it, so gh keeps its own login (`gh auth login`, stored in gnome-keyring). Exporting `GITHUB_TOKEN` would override gh's login.

One-time, per-machine:

1. Add age encryption to `~/.config/chezmoi/chezmoi.toml`:
   ```toml
   encryption = "age"

   [age]
   identity   = "~/.config/sops/age/keys.txt"
   recipients = [
     "age1eegxxwyv0lpdxyl9tlzkeh2l4d8vjq6gg3khzgudahf0x3qf0suqg6eexs",
     "age1wm4vykzkwvajmmphgd38a8pyj070za75kvlpg8kqpela8gtfc4ms4cdst0",
   ]
   ```
   Make sure `~/.config/sops/age/keys.txt` exists and contains a matching private key for at least one recipient.
2. Apply the secrets dir and zshrc so the decrypted file lands at `~/.config/secrets/github.env`:
   ```bash
   chezmoi apply ~/.config/secrets ~/.zshrc
   ```
3. Open a new shell and verify:
   ```bash
   mise token github                    # source should be MISE_GITHUB_TOKEN
   mise ls-remote neovim | tail -3      # should print versions, no 403
   ```

To rotate the token (or set it up on a brand-new machine that has the age key but not the encrypted blob yet):

```bash
# In any shell with the age key present:
read -rs T && printf 'export MISE_GITHUB_TOKEN=%q\n' "$T" > /tmp/secrets.env && unset T
chezmoi encrypt < /tmp/secrets.env > ~/.local/share/chezmoi/dot_config/private_secrets/encrypted_private_github.env
shred -u /tmp/secrets.env
chezmoi apply ~/.config/secrets
```

Generate the token at <https://github.com/settings/tokens> (classic, no scopes needed for public releases) or <https://github.com/settings/personal-access-tokens/new> (fine-grained, public repo read).

**Gotcha — `vfox:` backend does not honour the GitHub token.** mise's vfox bridge (`crates/vfox/src/lua_mod/hooks.rs`) makes its own HTTP calls and never injects the auth header, so vfox-backed tools (notably the default `neovim` plugin) keep 403'ing even with a valid token. The aqua backend authenticates correctly. When a tool is available both ways, prefer `aqua:`. That is why `neovim` is pinned as `"aqua:neovim/neovim" = "latest"` rather than `neovim = "stable"`.

## Claude Code GitHub MCP — PAT setup

The GitHub MCP server (`api.githubcopilot.com/mcp`) uses a Personal Access Token instead of OAuth. The token is stored in gnome-keyring via `secret-tool`; the `claude()` wrapper in `~/.zshrc` injects `$GITHUB_PAT` only when launching `claude` (never exported globally into every shell/child process), and `.chezmoiscripts/run_onchange_claude_mcp_servers.sh` registers the server with a literal `${GITHUB_PAT}` placeholder that Claude Code expands at runtime. Nothing sensitive is written to `~/.claude.json` or the repo.

One-time, per-machine:

1. Create a fine-grained PAT at <https://github.com/settings/personal-access-tokens/new>.
   Suggested permissions: Contents (R/W), Issues (R/W), Pull requests (R/W), Metadata (R) — scope to the repos you want Claude to touch.
2. Store it in the keyring (prompts for the token value):
   ```bash
   secret-tool store --label='GitHub MCP PAT' service github-mcp
   ```
3. Open a new shell so `$GITHUB_PAT` is set, then verify:
   ```bash
   claude mcp list   # github should show ✓ Connected
   ```

If the MCP entry drifts (wrong URL/header) after editing the chezmoi script, re-running `chezmoi apply` re-executes the onchange script, which removes and re-adds the `github` entry.
