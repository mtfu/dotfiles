# Create (or reuse) a git worktree and open it as an app space with Copilot and nvim. Replaces
# `herdr worktree create ... --focus` plus the worktree-copilot task file: agents and the other scripts
# call this. -Task is the task text; it is written to %LOCALAPPDATA%\herdr-worktree-tasks\<slug>.md and
# Copilot starts with "Read the task in <file> and do it.".
#   pwsh -File new-agent-space.ps1 -Repo C:\repos\x -Branch mtfu/feat/1-y [-Base origin/main] [-Path C:\repos\wt-1-y] [-Name 1-y] [-Task '...']
param(
    [Parameter(Mandatory)][string]$Repo,
    [Parameter(Mandatory)][string]$Branch,
    [string]$Base,
    [string]$Path,
    [string]$Name,
    [string]$Task
)
. "$PSScriptRoot\app.ps1"

# A linked worktree as -Repo: use its main checkout (herdr worktree create needed --cwd for the same reason).
$Repo = Split-Path (git -C $Repo rev-parse --path-format=absolute --git-common-dir)
$short = (($Branch -replace '^mtfu/', '' -replace '^[a-z]+/', '').ToLower() -replace '[^a-z0-9_-]+', '-').Trim('-')
if (-not $Path) { $Path = "C:\repos\wt-$short" }
if (-not $Name) { $Name = $short }

$open = Find-SpaceByFolder $Path
if ($open) {
    Invoke-HerdrApp space.select @{ id = [string]$open.id } | Out-Null
    return $open
}

if (-not (Test-Path $Path)) {
    git -C $Repo show-ref --quiet --verify "refs/heads/$Branch"
    if (-not $LASTEXITCODE) { git -C $Repo worktree add $Path $Branch }
    elseif ($Base) { git -C $Repo worktree add -b $Branch $Path $Base }
    else { git -C $Repo worktree add -b $Branch $Path }
    if ($LASTEXITCODE) { throw "git worktree add failed for $Branch" }
}

$taskFile = $null
if ($Task) {
    $taskFile = Join-Path (Get-TaskDir) "$(Get-BranchSlug $Branch).md"
    Set-Content $taskFile $Task -Encoding utf8
}
New-AgentSpace -Name $Name -Folder $Path -TaskFile $taskFile
