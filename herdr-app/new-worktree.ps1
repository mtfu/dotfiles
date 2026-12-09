# Create a worktree space from the repo of the folder you were in. keys.json alt-shift-n opens this in a
# new tab; that tab starts in the focused terminal's folder, so $PWD replaces HERDR_ACTIVE_PANE_CWD.
. "$PSScriptRoot\app.ps1"

& "$PSScriptRoot\..\herdr\sweep-worktree-folders.ps1"

$common = git -C $PWD rev-parse --path-format=absolute --git-common-dir 2>$null
if ($LASTEXITCODE -or -not $common) { Done "Not in a git repo: $PWD" }
$repo = Split-Path $common

Write-Host "Repo: $repo`n"
$branch = Read-Host 'New branch (<type>/<work-item>-<desc>, mtfu/ is added)'
if (-not $branch) { Done 'Cancelled.' }

git -C $repo fetch origin --quiet 2>$null
if ($LASTEXITCODE) { Write-Host 'git fetch failed, using the refs you already have.' }
git -C $repo show-ref --quiet --verify "refs/heads/$branch" 2>$null
$exists = -not $LASTEXITCODE
$remoteOnly = $false
if (-not $exists) { git -C $repo show-ref --quiet --verify "refs/remotes/origin/$branch" 2>$null; $exists = $remoteOnly = -not $LASTEXITCODE }
if (-not $exists -and -not $branch.StartsWith('mtfu/')) { $branch = "mtfu/$branch" }
Write-Host "Branch: $branch"

if ($remoteOnly) {
    $base = "origin/$branch"
    Write-Host "Base: $base"
} else {
    $default = git -C $repo symbolic-ref --short refs/remotes/origin/HEAD 2>$null
    $base = Read-Host "Base$(if ($default) { " [$default]" })"
    if (-not $base) { $base = $default }
}

try { & "$PSScriptRoot\new-agent-space.ps1" -Repo $repo -Branch $branch -Base $base | Out-Null }
catch { Done "Create failed: $_" }
Close-OwnTab
