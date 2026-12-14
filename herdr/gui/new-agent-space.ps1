# Create (or reuse) a git worktree and open it as an app space with the agent (the first installed one in
# flow.json) and nvim. Agents and the other scripts call this; I make my own worktrees with the app's New
# worktree menu. The checkout goes to <worktrees>\<repo>\<branch> (flow.json), like the app's own, and the
# space is left unnamed, so it nests under its repo in the sidebar. -Task is the agent's first message; for a story, point
# it at the vault (e.g. "Do story 3 in AI\<initiative>\START-HERE.md") rather than copying the story.
#   pwsh -File new-agent-space.ps1 -Repo C:\repos\x -Branch mtfu/feat/1-y [-Base origin/main] [-Task '...']
param(
    [Parameter(Mandatory)][string]$Repo,
    [Parameter(Mandatory)][string]$Branch,
    [string]$Base,
    [string]$Task
)
. "$PSScriptRoot\app.ps1"

# A linked worktree as -Repo: use its main checkout.
$Repo = Split-Path (git -C $Repo rev-parse --path-format=absolute --git-common-dir)
# A branch that is already checked out (e.g. in an older C:\repos\wt-* worktree) is reused there: git refuses a
# second worktree of it.
# Prune first, so a worktree whose folder was deleted doesn't count (prune only drops such registrations).
git -C $Repo worktree prune
$Path = $null
$worktree = $null
foreach ($line in git -C $Repo worktree list --porcelain) {
    if ($line -like 'worktree *') { $worktree = $line.Substring(9) -replace '/', '\' }
    elseif ($line -ceq "branch refs/heads/$Branch") { $Path = $worktree; break }
}
if ($Path -and (Normalize $Path) -eq (Normalize $Repo)) { throw "$Branch is checked out in the main checkout $Repo; switch it there first." }
if (-not $Path) { $Path = Get-WorktreePath $Repo $Branch }
# A new branch starts from origin's default branch, not from whatever the main checkout has checked out.
if (-not $Base) { $Base = git -C $Repo symbolic-ref --short refs/remotes/origin/HEAD 2>$null }

$open = Find-SpaceByFolder $Path
if ($open) {
    Invoke-HerdrApp space.select @{ id = [string]$open.id } | Out-Null
    # Not silently dropped: the caller (often an agent) sees this and can pass the task on.
    if ($Task) { Write-Warning "A space is already open for $Path; the task was not sent. Type it there." }
    return $open
}

if (-not (Test-Path $Path)) {
    git -C $Repo show-ref --quiet --verify "refs/heads/$Branch"
    if (-not $LASTEXITCODE) { git -C $Repo worktree add $Path $Branch }
    elseif ($Base) { git -C $Repo worktree add -b $Branch $Path $Base }
    else { git -C $Repo worktree add -b $Branch $Path }
    if ($LASTEXITCODE) { throw "git worktree add failed for $Branch" }
}

New-AgentSpace -Folder $Path -Task $Task
