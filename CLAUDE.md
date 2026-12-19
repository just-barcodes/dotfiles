# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

A [chezmoi](https://www.chezmoi.io/) dotfiles repo managing the home directory of an Arch Linux desktop/laptop. Chezmoi translates file names and script prefixes into instructions for how and when to deploy files.

## Instructions

Edit files in this repo and not in their "target locations". For exampe, when asked to to configure anything for neovim edit the nvims in here. After editing a source file, always apply the change. Never run a blanket `chezmoi apply` — always target only the edited file using its home-directory path:

```bash
chezmoi apply ~/.tmux.conf        # example for dot_tmux.conf
chezmoi apply ~/.config/ghostty/config.ghostty
```

## Key chezmoi conventions

| Source name           | Deployed as                                 |
| --------------------- | ------------------------------------------- |
| `dot_foo`             | `~/.foo`                                    |
| `private_dot_foo`     | `~/.foo` (mode 0600)                        |
| `foo.tmpl`            | Go template — rendered before deployment    |
| `run_once_foo.sh`     | Run once ever (state tracked in chezmoi DB) |
| `run_onchange_foo.sh` | Re-run whenever file content changes        |

Templates use `.chezmoi.osRelease.id` (`"arch"`, `"ubuntu"`, etc.) for OS-specific branching and `.machine` (`"desktop"`, `"laptop"` or `"headless"`) for machine-specific branching; the profile-to-package-group mapping lives in `.chezmoidata/packages.yaml` under `profiles:`. `.machine` is asked once at `chezmoi init` (`promptChoiceOnce` in `.chezmoi.toml.tmpl`; `--promptChoice "Machine type=laptop"` answers it non-interactively). Two boolean flags are set there too: `headless` (Coder workspaces via `CODER_WORKSPACE_NAME`, agent VMs via `DOTFILES_AGENTVM`) skips package installs and desktop configs and forces `machine = "headless"`; `agentvm` additionally leaves `~/.claude/settings.json` to Orca. On other machines that file is a chezmoi `modify_` script (`dot_claude/modify_settings.json.tmpl`): a jq merge that enforces only the managed keys (sm hooks, statusline, plugins, permissions) and leaves live-owned keys such as `model` and Orca's hook entries untouched. Promote a live allowlist entry by adding it to the script.

## Essential commands

```bash
chezmoi apply              # deploy all changes to home dir
chezmoi diff               # preview what apply would change
chezmoi status             # list files with pending changes
chezmoi add ~/.config/foo  # start tracking a new file
chezmoi edit ~/.tmux.conf  # edit source of a managed file, then apply
chezmoi re-add ~/.tmux.conf # sync home → source (after editing live file)
```

To lint before pushing (CI runs the same script for every profile in an Arch container, `.github/workflows/lint.yml`):

```bash
.github/lint.sh desktop    # or laptop / headless: renders all templates, applies into a temp home, shellchecks every script
```

To force a `run_once_` script to re-run:

```bash
chezmoi state delete-bucket --bucket=scriptState
```

## Repository layout

- `dot_config/` — XDG config dir (`~/.config/`), containing:
  - `nvim/` — Neovim config (lazy.nvim; the colorscheme follows the active palette in `dot_config/theme`, see `lua/plugins/colorscheme.lua`; plugin loading skipped when running inside VSCode via `vim.fn.exists("g:vscode")`)
  - `hypr/` — Hyprland WM (Lua config since 0.55) split into focused files: `hyprland.lua` (entry, `require`s the others), `keybindings.lua`, `input.lua`, `style.lua`, and `workspaces.lua` (an intentionally empty placeholder kept via the source name `empty_workspaces.lua` so `require("workspaces")` resolves). `hypridle.conf` is a separate program and stays in hyprlang format (hyprlock was replaced by quickshell's `Lock.qml`). `monitors.lua` is machine-local and not tracked by chezmoi. So is `local_apps.lua`, which picks which apps the mail/chat/tasks/music hotkeys (U/T/P/M) launch and whether they are grouped (format in `local_apps.lua.example`; the app catalog lives in `keybindings.lua`; without the file every installed default app launches, grouped).
  - `ghostty/config.ghostty` — primary terminal (replaced alacritty)
  - `quickshell/` — QML shell (QtQuick): the top bar, notification daemon, popups, control center, OSD and session lock (the swaync, swayosd, hyprlock and waybar configs are retired and removed via `.chezmoiremove`; the packages themselves are not uninstalled). `shell.qml` is the entry point; `Theme.qml`, `Notifications.qml`, `Backlight.qml` and `SystemStats.qml` are singletons; `Bar.qml` plus `bar/` are the bar and its modules, other widgets live in `components/`. Driven by `qs ipc call <notifs|osd|network|lock> ...`
  - `walker/`, `kanata/` — supporting Wayland stack; `walker/themes/minimal/item_menus-<menu>.xml` lays out elephant menu items as two columns (per menu; a generic item_menus.xml is ignored)
  - `elephant/menus/agents.lua` — walker "agents" menu over `sm-switch.sh list` (live agent sessions from sm); agent icons in `dot_local/share/icons/hicolor/scalable/apps/agent-*.svg`
  - `elephant/menus/sessions.lua` — walker "sessions" menu (tmux sessions, dirs, Orca worktrees) fed by the cache that `dot_local/bin/executable_sesh-picker` maintains (`sesh-picker refresh|list|open`)
  - `sesh/sesh.toml` — session manager config; `sesh/scripts/<session-name>.sh` — per-session startup scripts (see below)
- `dot_local/` — `~/.local/` (user binaries, systemd user units, etc.)
- `dot_orca/` — `~/.orca/`: `keybindings.json` for the Orca agent IDE (the only Orca setting that is a plain file; everything else lives in `~/.config/orca/` and is edited in Orca's Settings UI) plus `orca.yaml.example`, a per-repo template to copy into a repo root.
- `.chezmoiscripts/` — all `run_once_*` and `run_onchange_*` scripts live here. This is a chezmoi special directory: scripts run as normal, but the directory itself does not create a matching `~/.chezmoiscripts/` in the target. Notable contents:
  - `run_onchange_before_10-pacman-installs.sh.tmpl` — installs `packages.core.pacman` from `.chezmoidata/packages.yaml` with `pacman -S --needed --noconfirm` (no `-Syu`; upgrades are a separate path). Groups named in the `profiles:` map are profile-specific and only installed for the matching `.machine`. Fails if `.machine` is unset (re-run `chezmoi init`).
  - `run_once_before_20-install-paru.sh.tmpl`, `run_onchange_before_30-paru-installs.sh.tmpl` — build paru, then install `packages.core.paru` (AUR) the same way. The three `before_NN-` names pin the order pacman → paru → AUR packages ahead of every other script, so tool-dependent scripts (mise, fingerprint PAM, themes) find their tools on a fresh machine.
  - `run_onchange_after_enable_services.sh.tmpl` — enables NetworkManager, bluetooth, the fstrim/paccache/fwupd-refresh timers (and power-profiles-daemon on laptops) if not already enabled. greetd is enabled by its own script; time sync stays with archinstall's systemd-timesyncd.
  - `run_onchange_after_setup_informant.sh.tmpl` — adds the user to the `informant` group so `informant read` needs no sudo.
  - `run_onchange_after_setup_reflector.sh.tmpl` — writes `/etc/xdg/reflector/reflector.conf` (https mirrors in AT/CH/DE/FR, sorted by rate), adds a retry drop-in for `reflector.service` and enables `reflector.timer` (weekly).
  - `run_onchange_after_install_nftables.sh.tmpl` — writes `/etc/nftables.conf` (input chain only, default drop; from the tailnet only `sm` on tcp/4222 is allowed; no forward chain so docker keeps working) and enables it. Per-machine rules go in the unmanaged `/etc/nftables.d/local.nft`, added to the `local_input` chain.
  - `run_onchange_after_install_pam_greetd_keyring.sh.tmpl`, `run_onchange_after_setup_faillock.sh.tmpl` — append `pam_gnome_keyring` to `/etc/pam.d/greetd`; set `deny = 5` and `unlock_time = 300` in `faillock.conf`. Both edit package-owned files in place rather than replacing them.
  - `run_onchange_after_setup_snapper.sh.tmpl` — on a btrfs root, creates the snapper `root` config (handling archinstall's pre-mounted `@.snapshots`), timeline off, and enables `snapper-cleanup.timer`; snap-pac does the pre/post pacman snapshots.
  - `run_onchange_after_install_sm.sh.tmpl` — `go install`s `sm` (agentic sessions manager, used by the Claude hooks and the agents menu) into `~/.local/bin` unless a binary is already there, then enables `sm.service` (`dot_config/systemd/user/`). Skipped without go and on agent VMs.
  - `run_onchange_apt_installs.sh.tmpl` — Debian/Ubuntu installer, rendered from `apt.minimal` in `.chezmoidata/apt.yaml`. When `aptExtensive = true` is set under `[data]` in `~/.config/chezmoi/chezmoi.toml`, also adds the mise apt repo and installs `apt.extensive` (which includes `mise`). No-op on non-Debian hosts.
  - `run_onchange_mise_installs.sh.tmpl` — runs `mise install` for the tools pinned in `dot_config/mise/config.toml` (re-triggers on that file's hash); no-op if mise isn't installed
- `.chezmoidata/packages.yaml` — source of truth for Arch packages, plus the `profiles:` map (desktop/laptop/headless → core groups; `grub` is desktop-only, the laptop uses systemd-boot). `packages.core.{pacman,paru}` is installed on every apply; `packages.optional.{pacman,paru}` is never installed automatically and is managed interactively with `dot_local/bin/executable_pkgpick` (fzf: install, guarded remove, `--drift` to find explicit packages missing from both lists). Edit the YAML (not the scripts) to add or remove packages; new non-essential packages go under `optional`.
- `.chezmoidata/mise.yaml` — optional mise tools (`mise.optional`), never installed automatically; picked with `dot_local/bin/executable_misepick`, which writes them to `~/.config/mise/conf.d/optional.toml` (unmanaged). Always-installed mise tools stay in `dot_config/mise/config.toml`. npm globals go through mise's `npm:` backend, not a separate list.
- `.chezmoidata/skills.yaml` — agent skills (`skills.core`, a list of `{ source, skills? }` plus a shared `skills.agents` list) installed globally by `.chezmoiscripts/run_onchange_install_agent_skills.sh.tmpl` via `npx skills add` (skills.sh CLI). Canonical copies live in `~/.agents/skills`, read natively by Codex and OpenCode and symlinked into `~/.claude/skills`; Orca's Skills page scans the same folders. Removing an entry does not uninstall (`npx skills remove`).
- `.chezmoidata/apt.yaml` — Debian/Ubuntu package lists (`apt.minimal`, `apt.extensive`). Top-level keys must stay distinct from `packages.yaml` because chezmoi merges all `.chezmoidata/` files into one context.

## New machine bootstrap

See `BOOTSTRAP.md` (archinstall → `chezmoi init` → `chezmoi apply` → `pkgpick`). The first apply only installs `packages.core`; everything under `packages.optional` is installed on demand with `pkgpick`. `BOOTSTRAP.md`, `README.md` and `CLAUDE.md` are listed in `.chezmoiignore` so they never deploy to `~`.
