# Close finished worktrees across all repos (C:\repos, dotfiles). Runs in a popup bound to prefix+alt+c, or
# directly: pwsh -File prune-worktrees.ps1. Fetches each repo, shows every linked worktree in fzf with its
# state, closeable ones first; Tab picks, Enter removes the picked worktrees and their branches and clears
# their Branch cell in the vault's Stories.md.
#
# Closeable: no uncommitted changes, and the branch is merged into origin's default branch, or its folder is
# missing. Orphan folders are worktree folders git no longer knows about.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\worktree-common.ps1"

Remove-EmptyWorktreeFolders

$repoRoots = @(Get-ChildItem C:\repos -Directory) + (Get-Item "$env:USERPROFILE\dotfiles") |
    Where-Object { Test-Path (Join-Path $_.FullName '.git\worktrees') } |
    ForEach-Object FullName

# Where origin's branches were before the fetch prunes them: a 'gone' branch whose tip is past that point has
# commits that were never pushed, so it isn't closeable and deleting it asks.
$pushed = @{}
foreach ($repo in $repoRoots) {
    foreach ($ref in git -C $repo for-each-ref --format='%(refname:short) %(objectname)' refs/remotes/origin) {
        $refName, $sha = $ref -split ' ', 2
        $pushed["$repo|$refName"] = $sha
    }
}

Write-Host "Fetching $($repoRoots.Count) repos..."
$repoRoots | ForEach-Object -Parallel { git -C $_ fetch --prune --quiet origin 2>$null } -ThrottleLimit 8

$spaces = Get-WorktreeSpaces

$known = @{}
$rows = foreach ($repo in $repoRoots) {
    $default = git -C $repo symbolic-ref --short refs/remotes/origin/HEAD 2>$null
    if (-not $default) { $default = 'origin/master' }
    $entry = $null
    foreach ($line in (git -C $repo worktree list --porcelain) + '') {
        if ($line -like 'worktree *') { $entry = @{ Path = $line.Substring(9).Replace('/', '\') } }
        elseif ($line -like 'branch refs/heads/*') { $entry.Branch = $line.Substring(18) }
        elseif ($line -eq 'prunable' -or $line -like 'prunable *') { $entry.Prunable = $true }
        elseif (-not $line -and $entry) {
            $known[(Normalize $entry.Path)] = $true
            if ((Normalize $entry.Path) -ne (Normalize $repo)) {
                $branch = $entry.Branch
                $dirty = 0
                if ($entry.Prunable) { $state = 'missing' }
                else {
                    $dirty = @(git -C $entry.Path status --porcelain 2>$null).Count
                    $upstream = if ($branch) { git -C $repo for-each-ref --format='%(upstream:short)|%(upstream:track)' "refs/heads/$branch" } else { '' }
                    $remote, $track = "$upstream|".Split('|')[0, 1]
                    $state = if (-not $branch) { 'detached' }
                        elseif ($track -eq '[gone]') { 'gone' }
                        elseif (-not $remote) { 'unpushed' }
                        else {
                            git -C $repo merge-base --is-ancestor $branch $default 2>$null
                            if ($LASTEXITCODE -eq 0) { 'merged' } else { 'open' }
                        }
                }
                # No snapshot when an earlier fetch already pruned the remote branch: can't tell, so 'gone?'.
                if ($state -eq 'gone') {
                    $state = if (-not $pushed.ContainsKey("$repo|$remote")) { 'gone?' }
                        elseif ((git -C $repo rev-parse "refs/heads/$branch") -ne $pushed["$repo|$remote"]) { 'gone+' }
                        else { 'gone' }
                }
                $space = $spaces[(Normalize $entry.Path)]
                [pscustomobject]@{
                    Kind      = 'worktree'
                    State     = $state
                    Dirty     = $dirty
                    Closeable = ($state -in 'merged', 'missing') -and $dirty -eq 0
                    Repo      = Split-Path $repo -Leaf
                    RepoRoot  = $repo
                    Branch    = $branch
                    Space     = "$($space.Number)"
                    SpaceId   = $space.Id
                    Path      = $entry.Path
                }
            }
            $entry = $null
        }
    }
}

$orphans = @(Get-ChildItem C:\repos -Directory -Filter 'wt-*') + @(Get-ChildItem (Get-FlowSettings).worktrees -Directory -ErrorAction SilentlyContinue | Get-ChildItem -Directory) |
    Where-Object { -not $known[(Normalize $_.FullName)] -and -not (Test-Path (Join-Path $_.FullName '.git')) } |
    ForEach-Object {
        [pscustomobject]@{
            Kind = 'orphan'; State = 'orphan'; Dirty = 0; Closeable = $false; Repo = '-'; RepoRoot = $null
            Branch = '-'; Space = ''; SpaceId = $null; Path = $_.FullName
        }
    }

$all = @(@($rows) + @($orphans) | Where-Object { $_ } | Sort-Object @{ e = { -not $_.Closeable } }, Repo, Path)
if (-not $all) { Done 'No worktrees found.' }

$width = @{
    Repo   = ($all.Repo | Measure-Object Length -Maximum).Maximum
    Branch = ($all | ForEach-Object { "$($_.Branch)".Length } | Measure-Object -Maximum).Maximum
}
$lines = for ($i = 0; $i -lt $all.Count; $i++) {
    $r = $all[$i]
    $mark = if ($r.Closeable) { '+' } else { ' ' }
    $dirty = if ($r.Dirty) { "$($r.Dirty) changed" } else { '' }
    $label = '{0} {1,-8} {2,-10} {3,-4} {4} {5} {6}' -f $mark, $r.State, $dirty, $r.Space,
        $r.Repo.PadRight($width.Repo), "$($r.Branch)".PadRight($width.Branch), $r.Path
    "$i`t$label`t$($r.Path)"
}

$closeable = @($all | Where-Object Closeable).Count
$selectCloseable = 'clear-selection+first' + ('+select+down' * $closeable) + '+first'
$header = @'
Tab toggles, Enter removes the picked, Esc cancels. Closeable rows (+) start picked; ctrl-a picks them again.
+ closeable: clean, and the branch is merged or the folder is missing. gone+: commits after the last push. gone?: unknown.
Column 4 is the space (alt-N).
'@
$preview = 'git -C {3} status -sb 2>nul && git -C {3} log --oneline --decorate -8 2>nul || dir /b {3}'
$picked = $lines | fzf --multi --delimiter "`t" --with-nth 2 --layout reverse --header $header `
    --preview $preview --preview-window 'down,40%' `
    --bind "load:$selectCloseable" --bind "ctrl-a:$selectCloseable"
if (-not $picked) { return }
$targets = @($picked | ForEach-Object { $all[[int]($_ -split "`t")[0]] })

Write-Host "`nTo remove:"
$targets | ForEach-Object { Write-Host ("  {0,-8} {1}  {2}" -f $_.State, $_.Path, $_.Branch) }
if ($targets | Where-Object SpaceId) { Write-Host "`nTheir open spaces are closed first; that ends the terminals in them." }
if (-not (Confirm "`nRemove these $($targets.Count) and delete their branches?")) { Done 'Cancelled.' }

foreach ($t in $targets) {
    Write-Host "`n== $($t.Path)"
    if ($t.Kind -eq 'orphan') {
        $files = Get-ChildItem $t.Path -Recurse -Force -File -ErrorAction SilentlyContinue
        $mb = [math]::Round((($files | Measure-Object Length -Sum).Sum) / 1MB, 1)
        if (-not (Confirm "Not a git worktree ($($files.Count) files, $mb MB). Delete the folder?")) { continue }
        $folder = Get-Item -LiteralPath $t.Path -ErrorAction SilentlyContinue
        if (-not $folder -or $folder.LinkType -or (Test-Path -LiteralPath (Join-Path $folder.FullName '.git'))) {
            Write-Host 'Folder changed or linked. Skipping.'
            continue
        }
        try { Remove-Item -LiteralPath $folder.FullName -Recurse -Force; Write-Host 'Folder deleted.' } catch { Write-Host "Delete failed: $_" }
        continue
    }

    $force = $false
    if ($t.Dirty) {
        git -C $t.Path status --porcelain | Select-Object -First 20 | ForEach-Object { Write-Host "  $_" }
        if (-not (Confirm 'Uncommitted changes. Discard them and remove anyway?')) { continue }
        $force = $true
    }
    if ($t.State -eq 'missing') {
        if ($t.SpaceId) { Close-WorktreeSpace $t.SpaceId }
        git -C $t.RepoRoot worktree prune
        if ($LASTEXITCODE) { Write-Warning 'Worktree prune failed.'; continue }
        Write-Host 'Folder was already gone; pruned.'
    }
    else {
        $actual = git -C $t.Path branch --show-current
        if ($LASTEXITCODE -or "$actual" -cne "$($t.Branch)") { Write-Warning 'Checkout changed. Skipping.'; continue }
        if ($t.SpaceId -and (Normalize (Get-SourceCheckout $t.SpaceId)) -ne (Normalize $t.Path)) {
            Write-Warning 'Space changed. Skipping.'
            continue
        }
        $failure = Remove-Checkout -SpaceId $t.SpaceId -Checkout $t.Path -Repo $t.RepoRoot -Force:$force
        if ($failure) { Write-Host $failure; continue }
        Write-Host 'Worktree removed.'
    }

    if ($t.Branch) { Remove-HerdrBranch $t.RepoRoot $t.Branch $t.Path }
}

Remove-EmptyWorktreeFolders
Done "Done."
