# The GUI passes the original space explicitly. TUI popups inherit the active pane ID.
param([ValidateSet('gui','tui')][string]$Client = 'gui', [string]$SourceSpace)
if ($Client -eq 'tui') { . "$PSScriptRoot\..\tui\tui.ps1" }
else { . "$PSScriptRoot\..\gui\app.ps1" }

if ($Client -eq 'tui') { $SourceSpace = ($env:HERDR_ACTIVE_PANE_ID -split ':')[0] }
if (-not $SourceSpace) { Done 'No source space.' }
$checkout = Get-SourceCheckout $SourceSpace
if (-not $checkout) { Done 'No local worktree in this space.' }
if (-not (Test-Path (Join-Path $checkout '.git'))) {
    # The checkout was deleted outside herdr: no git to ask, so only unregister it and close the space.
    # The TUI knows the repo; the GUI space only has the folder.
    if ($Client -ne 'tui') { Done "The checkout is gone: $checkout. Close the space, and run 'git worktree prune' in its repo." }
    $repo = (Get-HerdrWorkspace $SourceSpace).worktree.repo_root
    Write-Host "Checkout: $checkout ($(if (Test-Path -LiteralPath $checkout) { 'no .git file' } else { 'folder is gone' }))"
    if (-not (Confirm 'Unregister this worktree and close its space? Its branch is kept.')) { Done 'Cancelled.' }
    $failure = Remove-Checkout -SpaceId $SourceSpace -Checkout $checkout -Repo $repo
    if ($failure) { Done $failure }
    Done 'Worktree removed.'
}
$gitDir = git -C $checkout rev-parse --path-format=absolute --git-dir
$common = git -C $checkout rev-parse --path-format=absolute --git-common-dir
$top = git -C $checkout rev-parse --show-toplevel
if (-not $top -or -not $common -or -not $gitDir -or $gitDir -eq $common -or (Normalize $top) -ne (Normalize $checkout)) {
    Done 'This space is not rooted at a linked worktree.'
}
$repo = Split-Path $common
$branch = git -C $checkout branch --show-current
Write-Host "Checkout: $checkout"
Write-Host "Branch:   $(if ($branch) { $branch } else { '(detached)' })"
if (-not (Confirm 'Remove this worktree and delete its branch?')) { Done 'Cancelled.' }
$dirty = git -C $checkout status --porcelain
if ($LASTEXITCODE) { Done 'Cannot check for changes.' }
if ($dirty) {
    $dirty | Select-Object -First 20 | ForEach-Object { Write-Host "  $_" }
    if (-not (Confirm 'Discard these changes and remove anyway?')) { Done 'Cancelled.' }
}
if ((Get-SourceCheckout $SourceSpace) -ne $checkout -or (git -C $checkout branch --show-current) -ne $branch) {
    Done 'Space or branch changed. Run again.'
}
$failure = Remove-Checkout -SpaceId $SourceSpace -Checkout $checkout -Repo $repo -Force:([bool]$dirty)
if ($failure) { Done $failure }
Write-Host 'Worktree removed.'
if ($branch) { Remove-HerdrBranch $repo $branch $checkout }
Done
