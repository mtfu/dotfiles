# Reopen a closed space: pick a folder zoxide knows. Runs in a popup bound to prefix+shift+o.
# A linked worktree reopens as a worktree space (so prefix+alt+d and worktree-copilot still work),
# any other folder as a plain space. A worktree that already has a space is just focused. Plain
# spaces aren't detected: their reported path follows the pane's folder (Main after `z`), not the space.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\worktree-common.ps1"

$dir = zoxide query --list | fzf --prompt 'open space> ' --reverse
if (-not $dir) { return }
$gitDir = git -C $dir rev-parse --path-format=absolute --git-dir 2>$null
$common = git -C $dir rev-parse --path-format=absolute --git-common-dir 2>$null
$linked = [bool]($gitDir -and $gitDir -ne $common)
try { Open-HerdrFolder $dir $linked }
catch {
    if (-not $linked) { Done "Open failed: $_" }
    Write-Host "Opening as a worktree failed ($_), opening as a plain space."
    try { Open-HerdrFolder $dir $false } catch { Done "Open failed: $_" }
}
