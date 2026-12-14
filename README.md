# dotfiles

Personal dotfiles for Windows + WSL/Linux. Installs programs, creates symbolic links, and keeps config in sync across machines.

## What's included

- **Neovim** — Lua config with `vim.pack`, LSP via Mason, Telescope, Treesitter
- **IdeaVim** — JetBrains/Rider config mirroring Neovim keymaps
- **Zsh** — Shell config, aliases, fzf/fd/bat/starship integration
- **PowerShell** — Profile with PSfzf, PSReadLine, git/docker fuzzy helpers, `killport` (kill by port, e.g. `killport 4710`, or pick listening ports in fzf)
- **Git** — Aliases, histogram diffs, auto-setup remote, worktree file copying and a secret scan (see [Git hooks](#git-hooks))
- **Windows Terminal** — Theme and profile config
- **AutoHotkey** — Windows-specific key remaps
- **Headless servers** — Minimal Neovim with OSC 52 clipboard over SSH, no plugins

## Windows setup

1. Enable **Developer Mode** (required for Treesitter symlinks)  
   Settings → System → For developers → Developer Mode
2. Run `setup.ps1` to install programs via winget/choco and create symbolic links

## Linux / WSL setup

1. Run `install.sh` to install programs and create symbolic links

## Headless server setup

For servers you only SSH into (Proxmox, Docker hosts, OMV), `install.sh` is
overkill — it installs zsh, Node, starship and a full plugin/LSP setup. Use
`install-server.sh` instead:

```bash
curl -fsSL https://raw.githubusercontent.com/mtfu/dotfiles/main/install-server.sh | bash
source ~/.bashrc
```

No clone required. It installs Neovim from the official AppImage (Debian 12
still ships 0.9.x, which is too old), writes a standalone
`~/.config/nvim/init.lua` with no plugins or LSP, and adds `v`/`vi`/`vim`
aliases plus `$EDITOR`.

The point of it is **clipboard over SSH**: yanks are sent to the local machine
via OSC 52, so copying from a remote editor lands in the Windows clipboard.

| Action              | Keys              |
| ------------------- | ----------------- |
| Copy out of Neovim  | `y` / `yy`        |
| Paste into Neovim   | `Ctrl+Shift+V`    |

Pasting *from* the system clipboard with `"+p` does not work — Windows Terminal
accepts OSC 52 writes but blocks reads. Use the terminal's own paste instead.

Re-running the script overwrites `init.lua` and upgrades Neovim to the latest
release, so it doubles as the update path.

## Post-install (all platforms)

Add to `~/.gitconfig.local`:
```ini
[user]
    email = your@email.com
    name = Your Name
```

See [Neovim post-install](#neovim-post-install) below for editor setup.

## Git hooks

Both hooks are git config-based hooks (`hook.<name>.event` / `.command`, tested on git 2.55). They run
alongside a repo's own `.git/hooks` scripts, so no `core.hooksPath` is needed. Older git ignores them.

### Copy ignored files into new worktrees (all repos)

A new worktree is a clean checkout, so ignored files such as Rider's `.idea/` and `.env` files are
missing. To bring them along, list them in a `.worktreeinclude` file at the root of the main checkout,
using `.gitignore` syntax:

```gitignore
.idea/
.env*
```

`git worktree add`, including `herdr worktree create`, then copies every file that is both ignored and
matched by `.worktreeinclude` from the main checkout. Existing files are never overwritten. Tracked
files, other ignored files (`bin/`, `obj/`) and normal checkouts are left alone.

- Commit `.worktreeinclude`, or keep it private by adding `.worktreeinclude` to `.git/info/exclude`.
- Disable it for one repo with `git config hook.worktreeinclude.enabled false`.

The hook is declared in [.gitconfig](.gitconfig), which runs [git/worktreeinclude.sh](git/worktreeinclude.sh)
through the `~/.config/git/worktreeinclude.sh` link that the setup scripts create.

### Secret scan before commit (all repos)
hout gitleaks installed, it prints a warning and lets the commit through.

- Check by hand: `git hook run pre-commit`
- Allow a false positive: add a `gitleaks:allow` comment on the line, or list it in `.gitleaksignore`
- Skip once: `git commit --no-verify`
- Disable for one repo: `git config hook.gitleaks.enabled false`

Debian 12 and Ubuntu 22.04 have no apt package; `install.sh` warns, and you install gitleaks from its
GitHub releases.

### Blocked words before commit (dotfiles only)

This repo is public, so a second `pre-commit` hook, [git/blocked-words.sh](git/blocked-words.sh), refuses
a commit here whose staged added lines contain a word from `~/.config/git/blocked-words.txt` (e.g.
employer-internal names). The list is kept on each machine and never committed, so publishing this
repo doesn't publish it. One word or phrase per line, matched case-insensitively anywhere in a line;
`#` comments allowed. Without the list it warns and lets the commit through. It runs through the
`~/.config/git/blocked-words.sh` link that the setup scripts create.

- Skip once: `git commit --no-verify`

## Neovim post-install

1. Open `nvim` — `vim.pack` auto-downloads missing plugins on startup
2. LSP servers and tools auto-install on first launch via Mason (`ensure_installed`), including Roslyn for C#
   (`roslyn-language-server`).
3. Treesitter parsers are compiled on install with zig (from `setupCorePrograms.ps1`) and Mason's `tree-sitter-cli`.
   On the very first launch Mason may still be installing the CLI; restart nvim once if parsers failed.

See [.config/nvim/NVIM_SETUP.md](.config/nvim/NVIM_SETUP.md) for full keymaps, LSP reference, and plugin commands.

## Herdr app

I use the herdr app (GUI on herdr-core); the herdr TUI setup is available in [herdr/tui](herdr/tui).
Keys, scripts and what each flow does are in [herdr/gui/README.md](herdr/gui/README.md).

Set these user environment variables on each machine:

| Variable | What | Example |
|---|---|---|
| `OBSIDIAN_VAULT` | The GTD vault: Main's `tasks` tab opens nvim on its `01 - Next Actions.md` | `$HOME\obsidian` at home, `$HOME\Obsidian-Work` at work |

Which agent new spaces start (the first installed one) and where worktrees go: [herdr/shared/flow.json](herdr/shared/flow.json).

### Branch names

Branches are named `mtfu/<type>/<work-item>-<short-desc>`, e.g. `mtfu/feat/9999-last-login`.
`<type>` is a [Conventional Commits](https://www.conventionalcommits.org/) type: `feat`, `fix`, `chore`,
`refactor`, `docs`, `test` or `ci`. The `mtfu/` prefix makes my branches easy to find
(`git branch -r --list 'origin/mtfu/*'`) and shows as a folder in Azure DevOps.

New worktrees: the app's space menu or + menu (**New worktree**), which puts them in `C:\wt\<repo>\<branch>`
(`worktrees.directory` in the app's `settings.json`). Type the `mtfu/` prefix yourself, and pull `main` first:
a new branch starts from what the folder has checked out.
