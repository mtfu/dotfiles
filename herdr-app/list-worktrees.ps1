# List the linked worktrees of my repos, open as app spaces or not, and jump to the picked one: focus its
# space, or open it as a new space with Copilot and nvim. keys.json alt-shift-w opens this in a new tab.
. "$PSScriptRoot\app.ps1"

$repoRoots = @(Get-ChildItem C:\repos -Directory) + (Get-Item "$env:USERPROFILE\dotfiles") |
    Where-Object { Test-Path (Join-Path $_.FullName '.git\worktrees') } |
    ForEach-Object FullName

# Assumes ls reports the folder a space was made with, not a pane's current one (the TUI's did the latter
# and needed a Main exception). Untested.
$world = Get-HerdrWorld
$spaces = @{}
$index = 0
foreach ($space in $world.spaces) {
    $index++
    if ($space.folder) { $spaces[(Normalize $space.folder)] = [pscustomobject]@{ Index = $index; Space = $space } }
}

$worktrees = foreach ($repo in $repoRoots) {
    $entry = $null
    foreach ($line in (git -C $repo worktree list --porcelain) + '') {
        if ($line -like 'worktree *') { $entry = @{ Path = $line.Substring(9).Replace('/', '\'); Skip = $false } }
        elseif ($line -like 'branch refs/heads/*') { $entry.Branch = $line.Substring(18) }
        elseif ($line -in 'bare', 'prunable' -or $line -like 'prunable *') { $entry.Skip = $true }
        elseif (-not $line -and $entry) {
            if (-not $entry.Skip -and (Normalize $entry.Path) -ne (Normalize $repo)) {
                $hit = $spaces[(Normalize $entry.Path)]
                $statuses = @($hit.Space.tabs.terminals | Where-Object app | ForEach-Object status) -join ','
                [pscustomobject]@{
                    Repo    = Split-Path $repo -Leaf
                    Branch  = $entry.Branch
                    Space   = "$($hit.Index)$(if ($hit.Space.active) { '*' })"
                    SpaceId = $hit.Space.id
                    Focused = [bool]$hit.Space.active
                    Agent   = $statuses
                    Path    = $entry.Path
                }
            }
            $entry = $null
        }
    }
}

if (-not $worktrees) { Done 'No worktrees found.' }

$worktrees = @($worktrees | Sort-Object Repo, Path)
$i = 0
$worktrees | ForEach-Object { $_ | Add-Member Pick (++$i) }
$worktrees | Format-Table Pick, Space, Repo, Branch, Agent, Path -AutoSize | Out-Host
Write-Host 'Space is empty for worktrees not open; picking one opens it as a new space. * is the space you are in.'

while ($true) {
    $answer = Read-Host 'Pick (Enter to close)'
    if (-not $answer) { Close-OwnTab; exit }
    $pick = $worktrees | Where-Object { "$($_.Pick)" -eq $answer.Trim() }
    if (-not $pick) { Write-Host "No worktree '$answer'."; continue }
    if ($pick.Focused) { Write-Host "Already in space $($pick.Space)."; continue }
    try {
        if ($pick.SpaceId) { Invoke-HerdrApp space.select @{ id = [string]$pick.SpaceId } | Out-Null }
        else { New-AgentSpace -Name ((Split-Path $pick.Path -Leaf) -replace '^wt-', '') -Folder $pick.Path | Out-Null }
        Close-OwnTab; exit
    } catch { Write-Host "Open failed: $_" }
}
