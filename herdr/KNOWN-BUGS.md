# Known bugs

Found in code review (2026-12-14), not fixed yet. Most important first.

1. **An abandoned branch clears its story without asking.** `Remove-HerdrBranch`
   (`shared/worktree-common.ps1`) counts a branch as merged when it is in origin's default branch, which is also
   true for a fresh branch with no commits of its own. Removing such a worktree deletes the branch and sets the
   story's Branch cell to `-` with no prompt. Fix: only count it as merged when the branch had commits of its own,
   otherwise ask.
2. **new-agent-space can open the wrong folder.** If `C:\wt\<repo>\<slug>` already exists, `gui/new-agent-space.ps1`
   skips `git worktree add` without checking it: it may be an empty folder left by a locked removal, or another
   branch with the same slug (`feat/x` and `feat-x` both give `feat-x`). Fix: run `Remove-EmptyWorktreeFolders`
   first, and throw when the folder's branch is not the one asked for.
3. **The first prompt to a just-started agent may not be submitted.** nvim's `herdr.lua` no longer presses Enter
   again for a fresh agent (the old `fresh` retry), and an agent reports idle before its input handles Enter.
   Check once by hand; if it happens, bring the retry back after the first `hc send`.
4. **TUI: removing a worktree whose folder has no `.git` file fails.** `shared/remove-worktree.ps1` sends it to
   `herdr worktree remove`, which git refuses. Only a fully deleted folder works. Fix: close the space and run
   `git worktree prune` instead.
5. **GUI: a space on a folder without `.git` says "The checkout is gone".** `shared/remove-worktree.ps1` only
   checks for `.git`, so a space on a plain folder or a repo subfolder gets that message and the wrong advice to
   run `git worktree prune`. Fix: only treat it as gone when the folder itself is missing.

## Not a bug, but check

- The Story Viewer (`ahk/focusprograms.ahk`) opens `~\obsidian` unless `STORY_VIEWER_VAULT` is set, while
  remove and prune clear branches in `~\Obsidian-Work\AI`. They only agree if the variable is set.
- Untested by hand: the TUI path for a deleted checkout folder, the `gone?` label in the prune popup, and the
  new agent pane's working folder after `:cd` in nvim.
