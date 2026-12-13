# Remove the focused space's worktree, then its branch. Runs in a popup bound to prefix+alt+d.
# Replaces herdr's native remove_worktree, which never deletes the branch and on Windows leaves an
# empty folder when the pane's processes still hold it (herdr runs git before they have exited).
$ErrorActionPreference = 'Stop'

function Confirm([string]$question) {
    (Read-Host "$question [y/N]") -match '^(y|yes|j|ja)$'
}

function Done([string]$message) {
    if ($message) { Write-Host $message }
    Read-Host 'Press Enter to close' | Out-Null
    exit
}

. "$PSScriptRoot\worktree-common.ps1"

& "$PSScriptRoot\sweep-worktree-folders.ps1"

$workspaceId = ($env:HERDR_ACTIVE_PANE_ID -split ':')[0]
$workspace = Get-HerdrWorkspace $workspaceId
if (-not $workspace) { Done "No focused space found (pane '$env:HERDR_ACTIVE_PANE_ID')." }
$worktree = $workspace.worktree
if (-not $worktree -or -not $worktree.is_linked_worktree) {
    Done "'$($workspace.label)' is not a linked worktree. Use prefix+alt+x to close the space instead."
}

$checkout = $worktree.checkout_path
$repo = $worktree.repo_root
$branch = $null
if (Test-Path (Join-Path $checkout '.git')) { $branch = git -C $checkout branch --show-current }

Write-Host "Space:    $($workspace.label)"
Write-Host "Checkout: $checkout"
Write-Host "Branch:   $(if ($branch) { $branch } else { '(none/detached)' })"
Write-Host ''
if (-not (Confirm 'Remove this worktree and delete its branch?')) { Done 'Cancelled.' }

$force = $false
if (Test-Path (Join-Path $checkout '.git')) {
    $dirty = git -C $checkout status --porcelain
    if ($dirty) {
        Write-Host "`nUncommitted changes:"
        $dirty | Select-Object -First 20 | ForEach-Object { Write-Host "  $_" }
        if (-not (Confirm 'Discard them and remove anyway?')) { Done 'Cancelled.' }
        $force = $true
    }
}

$failure = Remove-Checkout -WorkspaceId $workspaceId -Checkout $checkout -Repo $repo -Force:$force
if ($failure) { Done $failure }
Write-Host 'Worktree removed.'

if (-not $branch) { Done }
git -C $repo branch -d $branch 2>$null | Out-Null
if ($LASTEXITCODE -eq 0) {
    try { Clear-StoryBranch $branch $checkout } catch { Write-Host "Stories.md not updated: $_" }
    Done "Branch '$branch' deleted."
}

# Squash-merged PRs leave the branch's own commits unmerged, so -d refuses.
Write-Host "`nBranch '$branch' has commits that are not in $(git -C $repo branch --show-current):"
git -C $repo log --oneline -10 "HEAD..$branch" | ForEach-Object { Write-Host "  $_" }
if (Confirm 'Force-delete it anyway?') {
    git -C $repo branch -D $branch | Out-Null
    Done "Branch '$branch' deleted."
}
Done "Branch '$branch' kept."
