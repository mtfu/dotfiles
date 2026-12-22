# Settings, Git paths, story-table and herdr helpers for the popup scripts and plugins. Dot-source it.
function Confirm([string]$Question) {
    (Read-Host "$Question [y/N]") -match '^(y|yes|j|ja)$'
}

function Normalize([string]$Path) { $Path.Replace('\\?\', '').Replace('/', '\').TrimEnd('\').ToLowerInvariant() }

# My settings for these scripts and nvim's herdr.lua: flow.json next to this file.
#   agents: in priority order; the first whose `run` is on PATH is the agent new spaces start. `prompt` goes
#           before the first message (copilot -i <task>); without it the message is a plain argument.
#   worktrees: where worktrees go, <worktrees>\<repo>\<branch>.
function Get-FlowSettings { Get-Content (Join-Path $PSScriptRoot 'flow.json') -Raw | ConvertFrom-Json }

function Get-AgentEntry {
    $agent = (Get-FlowSettings).agents | Where-Object { Get-Command $_.run -CommandType Application -ErrorAction SilentlyContinue } | Select-Object -First 1
    if (-not $agent) { throw "None of the agents in flow.json is installed: $(((Get-FlowSettings).agents.run) -join ', ')." }
    $agent
}

# The agent command, with its first message when there is one.
function Get-AgentArgv([string]$Prompt) {
    $agent = Get-AgentEntry
    @($agent.run) + @($agent.args | Where-Object { $_ }) + $(if ($Prompt) { @($agent.prompt | Where-Object { $_ }) + $Prompt })
}

# Where a repo's worktree of a branch goes: <worktrees>\<repo>\<branch slug> (flow.json).
function Get-WorktreePath([string]$Repo, [string]$Branch) {
    Join-Path (Get-FlowSettings).worktrees (Join-Path (Split-Path $Repo -Leaf) (($Branch -replace '[^\p{L}\p{M}\p{N}._-]+', '-').Trim('-')))
}


# Deletes empty worktree folders (old C:\repos\wt-*, new <worktrees>\<repo>\<branch>) left by removed worktrees (Windows can't delete a folder a process still
# has as its working directory, so the empty folder stays). A live worktree always holds a .git file.
function Remove-EmptyWorktreeFolders {
    @(Get-ChildItem C:\repos -Directory -Filter 'wt-*' -ErrorAction SilentlyContinue) +
    @(Get-ChildItem (Get-FlowSettings).worktrees -Directory -ErrorAction SilentlyContinue | Get-ChildItem -Directory -ErrorAction SilentlyContinue) |
        # An unreadable folder counts as not empty, so it is skipped and never deleted.
        Where-Object { -not $_.LinkType -and -not $(try { Get-ChildItem -Force -LiteralPath $_.FullName -ErrorAction Stop } catch { $true }) } |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName -ErrorAction SilentlyContinue }
}

function Split-TableRow([string]$Line) {
    $t = $Line.Trim()
    if ($t.StartsWith('|')) { $t = $t.Substring(1) }
    if ($t.EndsWith('|')) { $t = $t.Substring(0, $t.Length - 1) }
    , ($t -split '\|')
}


# Sets the `Branch / worktree` cell to '-' in every Stories.md row naming this branch (and, if the cell names a
# folder, this checkout): the story viewer then shows the story as Done. The column is found by its header, so
# a Lane column after it is fine. Keeps the file's line endings.
function Clear-StoryBranch([string]$branch, [string]$checkout) {
    # The AI notes are in the vault; OBSIDIAN_VAULT is set per machine.
    $ai = Join-Path $env:OBSIDIAN_VAULT 'AI'
    if (-not (Test-Path $ai)) { return }
    $norm = { param($p) $p.Trim().TrimEnd('\', '/').Replace('/', '\') }
    $target = & $norm $checkout
    foreach ($file in Get-ChildItem $ai -Recurse -Filter 'Stories.md') {
        $text = [IO.File]::ReadAllText($file.FullName)
        $lines = $text -split '\r?\n'
        $rows = @(for ($i = 0; $i -lt $lines.Length; $i++) { if ($lines[$i].Trim().StartsWith('|')) { $i } })
        if ($rows.Count -lt 3) { continue }
        $head = @(Split-TableRow $lines[$rows[0]] | ForEach-Object { $_.Trim().ToLowerInvariant() })
        $branchCol = [array]::IndexOf(@($head | ForEach-Object { $_.StartsWith('branch') }), $true)
        $storyCol = [array]::IndexOf(@($head | ForEach-Object { $_.StartsWith('story') }), $true)
        if ($branchCol -lt 0) { continue }
        $changed = @()
        foreach ($r in $rows[2..($rows.Count - 1)]) {
            $cells = Split-TableRow $lines[$r]
            $ticks = @([regex]::Matches("$($cells[$branchCol])", '`([^`]+)`') | ForEach-Object { $_.Groups[1].Value })
            if (-not $ticks -or $ticks[0] -ne $branch) { continue }
            $paths = @($ticks | Select-Object -Skip 1 | Where-Object { $_ -match '^[A-Za-z]:[\\/]' })
            if ($paths -and -not ($paths | Where-Object { (& $norm $_) -ieq $target })) { continue }
            $cells[$branchCol] = ' - '
            $lines[$r] = $lines[$r].Substring(0, $lines[$r].Length - $lines[$r].TrimStart().Length) + '|' + ($cells -join '|') + '|'
            $changed += if ($storyCol -ge 0) { "$($cells[$storyCol])".Trim() } else { $branch }
        }
        if (-not $changed) { continue }
        $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
        [IO.File]::WriteAllText($file.FullName, ($lines -join $nl))
        $changed | ForEach-Object { Write-Host "Cleared Branch in $($file.Directory.Name)/Stories.md: $_" }
    }
}

# A removed remote ref does not prove a merge. Check the default branch before
# pruning, and distinguish a confirmed squash merge from abandoned work.
function Remove-HerdrBranch([string]$Repo, [string]$Branch, [string]$Checkout) {
    $base = git -C $Repo symbolic-ref --short refs/remotes/origin/HEAD 2>$null
    $merged = $false
    if ($base) {
        git -C $Repo merge-base --is-ancestor "refs/heads/$Branch" $base 2>$null
        $merged = $LASTEXITCODE -eq 0
    }
    if (-not $merged) {
        git -C $Repo log --oneline -10 "refs/heads/$Branch" --not --remotes
        if (-not (Confirm "Merge not verified. Delete branch '$Branch' anyway?")) { return }
    }
    git -C $Repo branch -d -- $Branch 2>$null | Out-Null
    if ($LASTEXITCODE) {
        if (-not (Confirm "Git refused normal deletion. Force-delete '$Branch'?")) { return }
        git -C $Repo branch -D -- $Branch | Out-Null
        if ($LASTEXITCODE) { Write-Warning "Could not delete $Branch"; return }
    }
    Write-Host "Branch '$Branch' deleted."
    if ($merged -or (Confirm "Was '$Branch' merged, e.g. by squash, and its story completed?")) {
        try { Clear-StoryBranch $Branch $Checkout } catch { Write-Host "Stories.md not updated: $_" }
    }
}

# herdr helpers for the popup scripts.
function Done([string]$Message) {
    if ($Message) { Write-Host $Message }
    Read-Host 'Press Enter to close' | Out-Null
    exit
}

function Get-WorktreeSpaces {
    $spaces = @{}
    $list = herdr workspace list | ConvertFrom-Json
    if ($LASTEXITCODE -or $list.error) { throw 'Cannot list herdr workspaces.' }
    foreach ($s in $list.result.workspaces) {
        if ($s.worktree.is_linked_worktree -and $s.label -ne 'Main') {
            $spaces[(Normalize $s.worktree.checkout_path)] = [pscustomobject]@{ Id = $s.workspace_id; Number = $s.number }
        }
    }
    $spaces
}

function Get-SourceCheckout([string]$Id) {
    $s = Get-HerdrWorkspace $Id
    if ($s.worktree.is_linked_worktree) { $s.worktree.checkout_path }
}

function Close-WorktreeSpace([string]$Id) {
    herdr workspace close $Id | Out-Null
    if ($LASTEXITCODE) { throw 'Cannot close herdr workspace.' }
}

function Open-HerdrFolder([string]$dir, [bool]$Linked) {
    if ($Linked) {
        $open = (Get-WorktreeSpaces)[(Normalize $dir)]
        if ($open) { herdr workspace focus $open.Id | Out-Null; return }
        $common = git -C $dir rev-parse --path-format=absolute --git-common-dir
        $result = herdr worktree open --cwd (Split-Path $common) --path $dir --focus | ConvertFrom-Json
        if ($LASTEXITCODE -or $result.error) { throw "Cannot open worktree $dir" }
    } else {
        herdr workspace create --cwd $dir --focus | Out-Null
        if ($LASTEXITCODE) { throw "Cannot open folder $dir" }
    }
}

function Get-HerdrWorkspace([string]$id) {
    (herdr workspace list | ConvertFrom-Json).result.workspaces | Where-Object workspace_id -eq $id
}

# Removes a linked worktree: through herdr when it is open as a space, otherwise with git.
# Returns an error message, or nothing on success.
function Remove-Checkout([string]$SpaceId, [string]$Checkout, [string]$Repo, [switch]$Force) {
    if ($SpaceId) {
        $removeArgs = @('worktree', 'remove', '--workspace', $SpaceId)
        if ($Force) { $removeArgs += '--force' }
        $response = herdr @removeArgs 2>&1 | Out-String | ConvertFrom-Json
        $message = $response.error.message
    }
    else {
        $gitArgs = @('-C', $Repo, 'worktree', 'remove')
        if ($Force) { $gitArgs += '--force' }
        $message = git @gitArgs $Checkout 2>&1 | Out-String
        if ($LASTEXITCODE -eq 0) { $message = $null }
    }
    if (-not $message) { return }

    $stillRegistered = (git -C $Repo worktree list --porcelain) -contains "worktree $($Checkout -replace '\\', '/')"
    if ($stillRegistered -or $message -notmatch 'Permission denied|not a working tree|Invalid argument|Directory not empty') {
        return "Remove failed: $($message.Trim())"
    }

    # Git already removed the worktree but couldn't delete the folder while a process still had it as
    # its working directory. Herdr then restarts the space's shells inside that folder, which keeps it
    # locked, so close the space first, then wait for the folder to be released and delete it if empty.
    Write-Host 'Git removed the worktree, but the folder is still locked. Closing the space and retrying...'
    if ($SpaceId -and (Get-HerdrWorkspace $SpaceId)) { herdr workspace close $SpaceId | Out-Null }
    $deadline = (Get-Date).AddSeconds(15)
    while (Test-Path $Checkout) {
        if (Get-ChildItem -Force $Checkout) { return "Folder is not empty, left as is: $Checkout" }
        try { Remove-Item $Checkout } catch {
            if ((Get-Date) -gt $deadline) { Write-Host "Folder still locked; the next new or remove deletes it: $Checkout"; break }
            Start-Sleep -Milliseconds 500
        }
    }
}
