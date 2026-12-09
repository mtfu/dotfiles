# herdr app port (experiment, untested)

A port of my TUI flows (`..\herdr`) to the **herdr app** (herdr-app, a GPUI desktop app on herdr-core).
The TUI files are untouched; both can live side by side. **Nothing here has run**: the app isn't installed,
so every script is written against the docs (`defaults/AGENTS.md`, `SKILL.md`, `src/window.rs`) only.

## Verdict per flow

| TUI flow | In the app | How |
|---|---|---|
| Agent status for Copilot | Native | Copilot 1.0.123 emits OSC 7501; `agent-detection\copilot.toml` and `herdr integration` aren't needed |
| next/prev agent (`ctrl+alt+i/u`) | Native | `agent.next` / `agent.prev` |
| focus agent 1–9 (`prefix+alt+N`) | Native | `alt-shift-N` → `agent.select:N` |
| next/prev tab (`ctrl+alt+m/n`) | Native | `tab.next` / `tab.prev` (`ctrl+alt+m` may type µ, see below) |
| next/prev space (`ctrl+alt+j/k`) | Native | `space.next` / `space.prev` |
| switch to space 1–9 | Native | default `alt-1..9` |
| zoom, split, settings, close space | Native | default `ctrl-shift-z`, `ctrl-shift-e`, `ctrl-,`; `alt-shift-x` → `space.close` |
| goto picker (`ctrl+alt+g`) | Native-ish | `app.palette` + the agents sidebar (no b/w/i/d state filter keys) |
| toasts when an agent finishes | Native | clickable toasts |
| cycle panes (`ctrl+alt+o`) | Approximate | `pane.go:right` / `:left`; no wrap-around cycling |
| Main space + jumps (`ctrl+alt+/`, `ctrl+alt+\`) | Ported | `main.ps1` (`alt-m`) builds Main and moves it first; then `alt-1` + `ctrl-2` (tasks) / `ctrl-1` (shell) are plain keys. No id cache |
| workspace-layout plugin (Copilot left zoomed, nvim right) | Ported, partly | `New-AgentSpace` in `app.ps1`. **Only spaces my scripts make** get it: the app has no event hooks, so a space made by hand stays one shell |
| worktree-copilot plugin + task file | Ported | `new-agent-space.ps1 -Task '...'`: same task folder and `.started.md` rename, Copilot started with `-i` |
| new worktree (`prefix+alt+n`) | Ported | `new-worktree.ps1` (`alt-shift-n`) |
| remove worktree + branch + Stories.md (`prefix+alt+d`) | Ported, reworked | `remove-worktree.ps1` (`alt-shift-d`). Two phases: closing a space ends its terminals, the script included, so it confirms in the space and finishes in a tab in Main |
| review PR (`prefix+alt+p`) | Ported | `review-pr.ps1` (`alt-shift-r`) |
| reopen space (zoxide + fzf, `prefix+shift+o`) | Ported | `open-space.ps1` (`alt-shift-o`) |
| list worktrees (`prefix+alt+l`) | Ported | `list-worktrees.ps1` (`alt-shift-w`) |
| open worktree (`prefix+alt+o`) | Covered | `open-space.ps1` / `list-worktrees.ps1`, or the app's `worktree` mod |
| `last_pane` (`ctrl+alt+p`), back-jump across spaces | **Lost** | no command; `pane.go` remembers focus only inside a tab |
| `open_notification_target` (`prefix+o`) | **Lost** | click the toast instead |
| prefix key (`ctrl+b` …) | **Lost** | keys.json has no chords or prefix; everything is one chord |
| popups over the layout | **Lost** | scripts run in a new tab that closes itself |

So: about 10 native, 8 ported through scripts, 4 lost. The porting was mostly mechanical. The hard parts
were the missing event hooks (layout only for scripted spaces) and remove-worktree killing itself.

## Install (when trying it)

1. Install the app from <https://herdr.dev> and read the installer before running it.
2. Link the config into `~\.config\herdr-app` (the app doesn't read `%APPDATA%\herdr\config.toml`). The app
   writes its own `keys.json` on first start, so move that aside first:
   ```powershell
   Move-Item ~\.config\herdr-app\keys.json ~\.config\herdr-app\keys.default.json
   New-Item -ItemType SymbolicLink ~\.config\herdr-app\keys.json -Target ~\dotfiles\herdr-app\keys.json
   New-Item -ItemType SymbolicLink ~\.config\herdr-app\themes\gruvbox.json -Target ~\dotfiles\herdr-app\themes\gruvbox.json
   ```
   `keys.json` = the shipped defaults + mine, since an edited keys file replaces the defaults. After an app
   upgrade, compare it with the new `defaults/keys.json`.
3. In `settings.json`: `"theme": "gruvbox"`, and `"worktrees": { "directory": "C:\\repos" }` for the
   shipped worktree mod. Short paths avoid Windows' 260-character limit.
4. Run `alt-m` once to build Main.

## Callers outside this folder that would need changing

- `mtfu-herdr` skill: the `herdr worktree create` + task file + `--focus` rules become
  `pwsh -File ~\dotfiles\herdr-app\new-agent-space.ps1 -Repo … -Branch … -Task '…'`; `herdr agent prompt` →
  the `task` argument or `hc send`.
- `obsidian-vault` skill: same worktree rule.
- nvim `.config\nvim\lua\config\herdr.lua`: uses `herdr pane send-text`; would need `hc` instead.
- Story viewer: the Branch cell `-` on removal still holds (`Clear-StoryBranch` is copied into `app.ps1`).

## Test first (unverified assumptions)

- **AltGr**: on Windows ctrl+alt is AltGr, and AltGr combinations that type a character go to the
  terminal. On a Danish keyboard `ctrl+alt+m` is µ; digits and `/` (`{`, `@`) are out, so the Main jump is
  now `alt-1`. Check every `ctrl-alt-*` key.
- `alt-shift-1..9` on a Danish layout (shift+1 is `!`): the key name may need to be `alt-!`.
- `alt-shift-o`, `alt-m`: make sure AHK (`focusprograms.ahk` binds alt+o/y/u) doesn't take them.
- `terminal.open` argv runs inside the interactive shell, and `$env:HC_TERMINAL_ID` is set there.
- `herdr-app ls`: `folder` is the space's starting folder, and `active` marks the shown space.
- `space.new {tab}` is the first tab's name; `space.move` / `tab.move` indexes are 1-based like `space.select`.
- `space.new {argv:["copilot","-i",…]}` starts Copilot with its task (else use `task`).
