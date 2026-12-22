# Known bugs

Found in code review (2026-12-14), not fixed yet.

1. **An abandoned branch clears its story without asking.** `Remove-HerdrBranch` (`worktree-common.ps1`) counts a
   branch as merged when it is in origin's default branch, which is also true for a fresh branch with no commits of
   its own. Removing such a worktree deletes the branch and sets the story's Branch cell to `-` with no prompt.
   Fix: only count it as merged when the branch had commits of its own, otherwise ask.

## Not a bug, but check

- The Story Viewer (`ahk/focusprograms.ahk`) opens `~\obsidian` unless `STORY_VIEWER_VAULT` is set, while
  remove and prune clear branches in `~\Obsidian-Work\AI`. They only agree if the variable is set.
- Untested by hand: removing a worktree whose checkout was deleted or lost its `.git`, and the `gone?` label in the
  prune popup.