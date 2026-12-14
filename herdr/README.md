# Herdr

The [GUI](gui/README.md) is the default. The [TUI](tui/KEYBINDINGS.md) is a fallback.
Both use [shared/flow.json](shared/flow.json) for agent priority and worktree paths.
GUI remote spaces use Herdr's SSH machine support. Worktree dialogs run locally.

| Action | Direct | After Ctrl+B | Shared script |
|---|---|---|---|
| Open a folder | Alt+Shift+O | Shift+O | open-space.ps1 |
| Remove a worktree | Alt+Shift+D | Alt+D | remove-worktree.ps1 |
| Prune worktrees | Alt+Shift+C | Alt+C | prune-worktrees.ps1 |

The GUI passes the source space ID to Remove. TUI bindings pass `-Client tui`
and use the active pane. The clients have separate workspace lists. Close other
clients holding a checkout before removing it.

Only merged or missing worktrees are preselected for pruning. If Git cannot verify
a merge into the default branch, confirm deletion separately. Only confirm story
completion after a merge. The fallback TUI's optional plugin hooks live in
`tui/plugins`. Linking config files does not enable plugins.
