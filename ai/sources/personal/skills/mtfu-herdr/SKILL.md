---
name: mtfu-herdr
description: >
  What herdr is and how I use it: the herdr app (GUI on herdr-core, `herdr-app` / `hc`). USE FOR: any
  mention of "herdr" or "herdr-app" (however spelled): spaces, tabs, panes, the sidebar, agent state,
  keybindings, settings, mods, layouts, `herdr-app do`, `hc`, remote machines, and anything that behaves
  differently "in herdr" than in a bare terminal. Never guess what herdr is; never give tmux or zellij
  advice. ALSO USE FOR: creating, opening, listing or removing a git worktree, or handing an agent a task
  in a new worktree, when HC_TERMINAL_ID is set (inside the app). DO NOT USE FOR: tmux, zellij, screen,
  Windows Terminal, or Ghostty/WezTerm questions that do not involve herdr.
---

# Herdr

**Herdr is an agent-aware terminal multiplexer.** I use the **herdr app**: a desktop GUI (`herdr-app`) on
**herdr-core** (`hc`), which owns the terminals. The herdr TUI is a fallback (`dotfiles\herdr\tui`); don't
suggest TUI config (`config.toml`, `[[keys.command]]`, `herdr worktree`, plugins) unless I ask about the TUI.

Concept model: **space → tab → pane (terminal) → agent**. The sidebar shows each agent's state.

Inside the app `HC_TERMINAL_ID` is set (e.g. `t16`).

## Config

`~\.config\herdr-app`: `settings.json`, `keys.json`, `themes\`, `layouts\`, `mods\`, `programs.json`. Its
`AGENTS.md` is the reference: read it before answering an app question, and don't invent commands. Linked
from `dotfiles\herdr\gui\` (by `updateSymbolicLinks.ps1`): `keys.json`, the gruvbox theme, the `mtfu`
layout and `mods\pane-nav`. `settings.json` is not linked: theme `gruvbox`, `worktrees.directory`
`C:\wt` (worktrees go to `C:\wt\<repo>\<branch>`; repos stay in `C:\repos`).

- `herdr-app do <command> <json>` runs a command; `<command>:<arg>` is shorthand (`layout.switch:mtfu`).
  Quote JSON in PowerShell with single quotes and no backslashes, or use the shorthand.
- `herdr-app commands` lists commands, `herdr-app ls` spaces/tabs/terminals, `herdr-app status`,
  `herdr-app check <mod dir>`.
- `hc ls [--json]`, `hc read t3`, `hc wait t3`, `hc send t3 "text"` (pastes **and presses Enter**).
- Remote machines: `hc machine ls`; `claude` (ssh host `claude`) is added. Ask before anything that uses
  SSH (my global rules).

## Agent

`~\dotfiles\herdr\shared\flow.json`: `agents` in priority order, the first installed one is what my scripts and nvim start (Claude, Codex, Copilot); `prompt` is what goes before its first message (`-i` for Copilot). `worktrees` is where worktrees go.
`space.new` / `tab.new` take `argv` and `task`: `task` is the agent's first message, so it works for any agent.

## Worktrees and tasks

Create a worktree for an agent with:

```
pwsh -File ~\dotfiles\herdr\gui\new-agent-space.ps1 -Repo <main checkout> -Branch mtfu/<type>/<id>-<desc> -Task '<self-contained task>' [-Base <ref>]
```

It creates `C:\wt\<repo>\<branch>` (the same place as the app's New worktree) from origin's default branch
(unless `-Base`) and opens a focused space with the agent and nvim; the task is the agent's first message.
The space is unnamed, so it nests under its repo. If the space is already open, the task is **not** sent: it
warns, and you send it with `hc send` or tell me. The story's `Branch / worktree` cell in Stories.md is still filled
by the agent or me (`obsidian-vault` skill); the story viewer finds the PR by it.

- **Always pass a task.** The worktree is where I continue, so its agent must start with the context. Make
  it self-contained, but point at the vault instead of copying it: name the notes to read (for an ADO story the initiative's `START-HERE.md`, `Tasks.md`,
  `Stories.md`; `obsidian-vault` skill), list open questions, and say to raise them with me and write no code
  until they're answered. Create without a task only when I say so.
- Branch names: `mtfu/<type>/<work-item>-<short-desc>`, type a Conventional Commits type.
- Removing goes through `remove-worktree.ps1` (`alt-shift-d`): it closes the space, removes the worktree,
  deletes the branch (asks before `-D`), and clears the story's Branch cell. Don't remove worktrees with
  plain git while a space is open in them: Windows keeps the folder locked.
- Prompting a running agent: `hc send <terminal> "<text>"`.

## My keys (`keys.json`)

I make, open and list my own worktrees with the app: the space menu or + menu's **New worktree** /
**Open worktree** (it starts a new branch from what the folder has checked out, and doesn't add `mtfu/`).

| Action | Key |
|---|---|
| Main space, tasks tab / shell tab | `ctrl-alt-/` / `ctrl-alt-\` |
| Remove this space's worktree and branch | `alt-shift-d` |
| Prune finished worktrees, all repos (fzf) | `alt-shift-c` |
| Space 1–9 / next, previous space | `alt-1..9` / `ctrl-alt-j`, `ctrl-alt-k` |
| Agent 1–9 / next, previous agent | `alt-shift-1..9` / `ctrl-alt-u`, `ctrl-alt-i` |
| Next, previous tab | `ctrl-alt-m`, `ctrl-alt-n` |
| Cycle panes in the tab / back to last pane | `ctrl-alt-o` / `ctrl-alt-p` |
| Go to a space, tab or agent | `ctrl-b g` / `ctrl-alt-g` / `ctrl-b w` / `ctrl-shift-k` |
| Palette | `ctrl-shift-p` |

The TUI's `ctrl-b` prefix chords also exist. Chords to avoid: `ctrl+alt+t` (Windows Terminal), `alt+o` /
`alt+y` / `alt+u` (AHK). The app takes every key, so Alt+F4 doesn't close it; that's fine.

The app has no event hooks: a space made by hand is one shell. Add nvim with `ctrl-b v` + `nvim`, and zoom the agent with `ctrl-b z`.

**Main space**, created once with `pwsh ~/dotfiles/herdr/gui/main.ps1` (spaces survive restarts): tab `shell` (a shell in `~`) and tab `tasks` (the
agent next to nvim on `01 - Next Actions.md`). `ctrl-alt-/` and `ctrl-alt-\` jump there, or say it's missing.

## Rules

- When choosing keys, read my nvim keymaps (`dotfiles\.config\nvim\lua\config\`) and `dotfiles\.ideavimrc`
  first and reuse their mnemonics.
- Don't invent commands, args or keys: check `herdr-app commands` or the app's `AGENTS.md`.
- Prefer the app's native features (worktree mod, `task`, layouts) over a script; a script only where the
  app can't do it (Branch cell, prune across repos). A PR review is the `mtfu-review-pr` skill.
