# herdr app setup

My setup for the **herdr app** (herdr-app, a GPUI desktop app on herdr-core). The fallback TUI is in `../tui`. Checked against herdr-app 0.1.21. My settings are in `../shared/flow.json`: the agents in priority order (the first installed one starts), and where worktrees go.

## Verdict per flow

| TUI flow | In the app | How |
|---|---|---|
| Agent status for Copilot | Native | Copilot 1.0.123 emits OSC 7501; `agent-detection\copilot.toml` and `herdr integration` aren't needed |
| next/prev agent (`ctrl+alt+u/i`) | Native | `agent.next` / `agent.prev` |
| focus agent 1–9 (`prefix+alt+N`) | Native | `alt-shift-N` → `agent.select:N` |
| next/prev tab (`ctrl+alt+m/n`) | Native | `tab.next` / `tab.prev` (needs the AltGr layout, see below) |
| next/prev space (`ctrl+alt+j/k`) | Native | `space.next` / `space.prev` |
| switch to space 1–9 | Native | default `alt-1..9` |
| zoom, split, settings, close space | Native | default `ctrl-shift-z`, `ctrl-shift-e`, `ctrl-,`; `alt-shift-x` → `space.close` |
| Go to (`ctrl+b g`, `ctrl+alt+g`) | Native | `mod.open:picker` searches spaces, tabs and agents. `ctrl+shift+p` opens the command palette. |
| toasts when an agent finishes | Native | clickable toasts |
| cycle panes (`ctrl+alt+o`) | Ported | `mods\pane-nav` (`pane-nav.next` / `.prev`), with wrap-around |
| Main space + jumps (`ctrl+alt+/`, `ctrl+alt+\`) | Ported | Main is created once with `pwsh ~/dotfiles/herdr/gui/main.ps1` (spaces survive restarts). `ctrl-alt-/` and `ctrl-alt-\` are `pane-nav.main-tasks` / `.main-shell`: they select Main's tab directly, or say it's missing |
| workspace-layout plugin (agent left zoomed, nvim right) | Ported, partly | `New-AgentSpace` in `app.ps1`, for spaces my scripts make (the app has no event hooks). In a space made by hand: `ctrl-b v`, `nvim`, then `ctrl-b z` on the agent |
| worktree-copilot plugin + task file | Native | `new-agent-space.ps1 -Task '...'` starts the agent with the task as its first message (`copilot -i …` / `claude …`); no task files. For a story, the task points at the vault |
| new worktree (`prefix+alt+n`) | Native | the space menu or + menu's New worktree; checkouts in `C:\wt\<repo>\<branch>` |
| remove worktree + branch + Stories.md (`prefix+alt+d`) | Ported, reworked | `remove-worktree.ps1` (`alt-shift-d`). The dialog captures the source space ID and runs outside it |
| prune worktrees across repos (`prefix+alt+c`) | Ported | `prune-worktrees.ps1` (`ctrl-b alt-c`, `alt-shift-c`). Runs independently of the spaces it closes |
| review PR (`prefix+alt+p`) | Skill | tell an agent "review PR <url>": the `mtfu-review-pr` skill makes the worktree space (`new-agent-space.ps1`) and reviews there |
| open / list worktrees, reopen a space (`prefix+alt+o`, `prefix+alt+l`, `prefix+shift+o`) | Native | the menu's Open worktree, and the sidebar nests worktree spaces under their repo |
| `last_pane` (`ctrl+alt+p`), back-jump across spaces | Ported | `mods\pane-nav` (`pane-nav.last`) records focus and jumps back across tabs and spaces. Mod commands only reach a shown copy, so it sits in an empty strip of `layouts\mtfu.json`, a clone of `main` that no longer gets upgrades |
| `open_notification_target` (`prefix+o`) | **Lost** | click the toast instead |
| prefix key (`ctrl+b` …) | Native | keys.json takes key sequences (`"ctrl-b v"`); the TUI's prefix keys are mirrored, except `o` (lost above) and `q` (no detach) |
| resize mode (`prefix+r`, then h/j/k/l) | Ported, partly | no modes in the app, so `pane.resize` (40px a step): `ctrl-b r h/j/k/l` is one step per sequence; `alt-shift-←↓↑→` repeats while held |
| popups over the layout | Ported | pane-nav opens open-space, remove-worktree and prune-worktrees in terminal dialogs. Each runs in a separate hc terminal in HOME and closes on exit |

So: about 11 native, 10 ported through scripts and mods, 2 lost. The porting was mostly mechanical. The hard parts
were the missing event hooks (layout only for scripted spaces) and remove-worktree killing itself.

## Install (when trying it)

1. Install the app from <https://herdr.dev> and read the installer before running it.
2. Run `..\updateSymbolicLinks.ps1`: it links `keys.json`, `themes\gruvbox.json`, `layouts\mtfu.json` and
   `mods\pane-nav` into `~\.config\herdr-app`
   (the app doesn't read `%APPDATA%\herdr\config.toml`), replacing the `keys.json` the app writes on first start.
   Pick the `mtfu` layout (palette → layout), else `ctrl+alt+o/p` do nothing.
   `keys.json` = the shipped defaults + mine, since an edited keys file replaces the defaults. After an app
   upgrade, compare it with the new `defaults/keys.json`.
3. In `settings.json`: `"theme": "gruvbox"`, and `"worktrees": { "directory": "C:\\wt" }` for the
   shipped worktree mod. Short paths avoid Windows' 260-character limit.
4. Run `pwsh ~\dotfiles\herdr\gui\main.ps1` once: it makes the `Main` space (tab `shell`, tab `tasks` with the agent and nvim on `01 - Next Actions.md`).

## Callers outside this folder

- `mtfu-herdr` skill: describes the app only.
- nvim `.config\nvim\lua\config\herdr.lua`: uses `herdr-app` / `hc` when `HC_TERMINAL_ID` is set.
- `obsidian-vault` skill (work PC): still names `herdr worktree create`; change it there to `new-agent-space.ps1`.
- Story viewer: `remove-worktree.ps1` and prune clear the Branch cell in `~\Obsidian-Work\AI` to `-` (`app.ps1`).

## Test first (unverified assumptions)

- **AltGr**: on Windows ctrl+alt is AltGr, and when ctrl+alt+key types a character on the layout, the
  app types it and skips the binding (herdr-app#12, no setting for it). `..\..\us-intl` is a US layout whose
  AltGr only types æ ø å (z/l/w), so every other `ctrl-alt-*` key reaches the app. Don't bind
  `ctrl-alt-z/l/w`. Check every `ctrl-alt-*` key.
- `ctrl-b shift-1..9` and `ctrl-b shift-/`: like `alt-shift-1..9`, the key name may need to be `!`, `?`.
- `alt-shift-1..9` on a Danish layout (shift+1 is `!`): the key name may need to be `alt-!`.
- make sure AHK (`focusprograms.ahk` binds alt+o/y/u) doesn't take them.
- `terminal.open` argv runs inside the interactive shell, and `$env:HC_TERMINAL_ID` is set there.
- `herdr-app ls`: `folder` is the space's starting folder, and `active` marks the shown space.
- `space.new {tab}` is the first tab's name; `space.move` / `tab.move` indexes are 1-based like `space.select`.
- `space.new {argv, task}`: checked 2026-12-13, the reply is `{space, tab, terminal}` and the nvim split works.
  `task` itself is untested with a real agent: with `claude` it should arrive as the first message.
