# Remove the focused space's worktree, then its branch. keys.json alt-shift-d opens this in a new tab.
# Two phases, because closing a space ends every terminal in it, this script included:
#   1. (in the doomed space) show what goes and confirm;
#   2. (-Space set, in a tab of Main, or a temporary space at the repo) close the space, remove the
#      worktree with git, delete the branch, clear its Stories.md Branch cell.
param([string]$Space, [string]$Checkout, [switch]$Force)
. "$PSScriptRoot\app.ps1"

function Confirm([string]$question) { (Read-Host "$question [y/N]") -match '^(y|yes|j|ja)$' }

if (-not $Space) {
    $own = Get-OwnTab
    if (-not $own) { Done "Can't find this tab's space (HC_TERMINAL_ID '$env:HC_TERMINAL_ID')." }
    $checkout = $own.Space.folder -replace '/', '\'
    $gitDir = git -C $checkout rev-parse --path-format=absolute --git-dir 2>$null
    $common = git -C $checkout rev-parse --path-format=absolute --git-common-dir 2>$null
    if (-not $gitDir -or $gitDir -eq $common) {
        Done "'$($own.Space.name)' is not a linked worktree. Close the space instead (ctrl-shift-w on its last tab)."
    }
    $branch = git -C $checkout branch --show-current
    Write-Host "Space:    $($own.Space.name)"
    Write-Host "Checkout: $checkout"
    Write-Host "Branch:   $(if ($branch) { $branch } else { '(none/detached)' })"
    Write-Host ''
    if (-not (Confirm 'Remove this worktree and delete its branch?')) { Done 'Cancelled.' }
    $force = $false
    $dirty = git -C $checkout status --porcelain
    if ($dirty) {
        Write-Host "`nUncommitted changes:"
        $dirty | Select-Object -First 20 | ForEach-Object { Write-Host "  $_" }
        if (-not (Confirm 'Discard them and remove anyway?')) { Done 'Cancelled.' }
        $force = $true
    }

    $argv = @('pwsh', '-NoProfile', '-File', $PSCommandPath, '-Space', [string]$own.Space.id, '-Checkout', $checkout)
    if ($force) { $argv += '-Force' }
    $main = Find-SpaceByName 'Main'
    if ($main) { Invoke-HerdrApp tab.new @{ name = 'remove worktree'; space = [string]$main.id; folder = $HOME; argv = $argv } | Out-Null }
    else { Invoke-HerdrApp space.new @{ name = 'remove worktree'; folder = (Split-Path $common); argv = $argv } | Out-Null }
    exit
}

$repo = Split-Path (git -C $Checkout rev-parse --path-format=absolute --git-common-dir)
$branch = git -C $Checkout branch --show-current
Invoke-HerdrApp space.close @{ id = $Space; confirmed = $true } | Out-Null

# The space's shells held the folder; wait until Windows lets go of it.
$removeArgs = @('-C', $repo, 'worktree', 'remove', $Checkout)
if ($Force) { $removeArgs += '--force' }
$deadline = (Get-Date).AddSeconds(15)
while ($true) {
    git @removeArgs 2>&1 | Out-Null
    if (-not $LASTEXITCODE -and -not (Test-Path $Checkout)) { break }
    $registered = (git -C $repo worktree list --porcelain) -contains "worktree $($Checkout -replace '\\', '/')"
    if (-not $registered -and (Test-Path $Checkout) -and -not (Get-ChildItem -Force $Checkout)) {
        try { Remove-Item $Checkout; break } catch {}
    }
    if ((Get-Date) -gt $deadline) {
        if ($registered) { Done "git worktree remove failed: $(git @removeArgs 2>&1)" }
        Write-Host "Folder still locked; the next new or remove deletes it: $Checkout"
        break
    }
    Start-Sleep -Milliseconds 500
}
Write-Host 'Worktree removed.'

if (-not $branch) { Done }
git -C $repo branch -d $branch 2>$null | Out-Null
if ($LASTEXITCODE -eq 0) {
    try { Clear-StoryBranch $branch $Checkout } catch { Write-Host "Stories.md not updated: $_" }
    Done "Branch '$branch' deleted."
}

Write-Host "`nBranch '$branch' has commits that are not in $(git -C $repo branch --show-current):"
git -C $repo log --oneline -10 "HEAD..$branch" | ForEach-Object { Write-Host "  $_" }
if (Confirm 'Force-delete it anyway?') {
    git -C $repo branch -D $branch | Out-Null
    Done "Branch '$branch' deleted."
}
Done "Branch '$branch' kept."
