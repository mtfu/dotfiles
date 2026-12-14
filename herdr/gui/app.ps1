# GUI adapter. Popup terminals run outside the space they manage.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\shared\worktree-common.ps1"

# Runs `herdr-app do <command>` and returns the parsed JSON; throws on {error}.
function Invoke-HerdrApp([string]$Command, [hashtable]$Arguments = @{}) {
    $json = $Arguments | ConvertTo-Json -Compress -Depth 5
    $out = herdr-app do $Command $json 2>&1 | Out-String
    $result = $out | ConvertFrom-Json -ErrorAction SilentlyContinue
    if ($LASTEXITCODE -or -not $result -or $result.error) {
        throw "herdr-app do $Command failed: $(if ($result.error) { $result.error } else { $out.Trim() })"
    }
    $result
}

# {spaces:[{id,name,folder,machine,active,tabs:[{id,name,active,terminals:[{terminal,pane,status,app}]}]}]}
function Get-HerdrWorld { herdr-app ls | Out-String | ConvertFrom-Json }

function Get-OwnTab {
    foreach ($space in (Get-HerdrWorld).spaces) {
        foreach ($tab in $space.tabs) {
            if ($tab.terminals.terminal -contains $env:HC_TERMINAL_ID) {
                return [pscustomobject]@{ Space = $space; Tab = $tab }
            }
        }
    }
}

function Close-OwnTab {
    $own = Get-OwnTab
    if ($own) { Invoke-HerdrApp tab.close @{ id = [string]$own.Tab.id; confirmed = $true } | Out-Null }
}

# Standalone dialogs close on exit. A legacy tab closes explicitly.
function Done([string]$Message) {
    if ($Message) { Write-Host $Message }
    Read-Host 'Press Enter to close' | Out-Null
    Close-OwnTab
    exit
}

function Find-SpaceByFolder([string]$Folder) {
    (Get-HerdrWorld).spaces | Where-Object { -not $_.machine -and $_.folder -and (Normalize $_.folder) -eq (Normalize $Folder) } |
        Select-Object -First 1
}

function Find-SpaceByName([string]$Name) {
    (Get-HerdrWorld).spaces | Where-Object name -eq $Name | Select-Object -First 1
}

function Find-Pane([string]$Terminal) {
    foreach ($space in (Get-HerdrWorld).spaces) {
        foreach ($tab in $space.tabs) {
            $hit = $tab.terminals | Where-Object terminal -eq $Terminal | Select-Object -First 1
            if ($hit) { return $hit.pane }
        }
    }
}

# A space with the agent left (zoomed) and nvim right (the app has no event hooks, so scripts do this).
# -Task goes to the agent as its first message, in argv (Get-AgentArgv: copilot -i <task>, claude <task>). Not the app's
# `task`: it appends the text as a bare argument, which Claude takes but Copilot needs -i for. Both pass the
# text through unchanged (checked 2026-12-13 with quotes, backticks, $ and newlines).
function New-AgentSpace([string]$Name, [string]$Folder, [string]$Task, [switch]$NoCopilot) {
    # Unnamed (no -Name), a space follows its folder and nests under its repo in the sidebar.
    $spaceArgs = @{ folder = $Folder; focus = $true }
    if ($Name) { $spaceArgs.name = $Name }
    if (-not $NoCopilot) {
        $spaceArgs.argv = @(Get-AgentArgv $Task)
    }
    $created = Invoke-HerdrApp space.new $spaceArgs
    $pane = Find-Pane ([string]$created.terminal)
    if ($pane) {
        Invoke-HerdrApp pane.split @{ direction = 'right'; pane = [string]$pane; argv = @('nvim') } | Out-Null
        Invoke-HerdrApp pane.zoom @{ pane = [string]$pane } | Out-Null
    }
    $created
}

# Removes a linked worktree with git, closing its space first; the space's shells hold the folder, so wait
# until Windows lets go of it. Returns an error message, or nothing on success.
function Remove-Checkout([string]$SpaceId, [string]$Checkout, [string]$Repo, [switch]$Force) {
    if ($SpaceId) {
        $own = Get-OwnTab
        if ($own -and [string]$own.Space.id -eq $SpaceId) { return "Skipped: this script runs in that space." }
        Invoke-HerdrApp space.close @{ id = $SpaceId; confirmed = $true } | Out-Null
    }
    $removeArgs = @('-C', $Repo, 'worktree', 'remove', $Checkout)
    if ($Force) { $removeArgs += '--force' }
    $entry = "worktree $($Checkout -replace '\\', '/')"
    # $true or $false only when git answered: the main worktree is always listed, so no output is a failure.
    # A failed list must never read as "unregistered", or the recursive delete below could hit a dirty worktree.
    $isRegistered = {
        $list = git -C $Repo worktree list --porcelain 2>$null
        if ($LASTEXITCODE -or -not $list) { return $null }
        $list -contains $entry
    }
    $wasRegistered = (& $isRegistered) -eq $true
    $deadline = (Get-Date).AddSeconds(15)
    while ($true) {
        $message = git @removeArgs 2>&1 | Out-String
        if (-not $LASTEXITCODE -and -not (Test-Path -LiteralPath $Checkout)) { return }
        $known = & $isRegistered
        $registered = $known -ne $false
        if ($known -eq $false -and -not (Test-Path -LiteralPath $Checkout)) { return }
        # Git deletes the files first and unregisters even when some deletes fail (held by a process that is
        # still closing), so git can't retry: delete the leftovers here. Only a folder that was a registered
        # worktree when this call started.
        if ($known -eq $false -and $wasRegistered) {
            try { Remove-Item -LiteralPath $Checkout -Recurse -Force; return } catch {}
        }
        if ((Get-Date) -gt $deadline) {
            if ($registered) { return "Remove failed: $($message.Trim())" }
            if ((Test-Path -LiteralPath $Checkout) -and (Get-ChildItem -Force -LiteralPath $Checkout)) { return "Folder is not empty, left as is: $Checkout" }
            Write-Host "Folder still locked; the next run deletes it: $Checkout"
            return
        }
        Start-Sleep -Milliseconds 500
    }
}

function Get-WorktreeSpaces {
    $spaces = @{}
    $number = 0
    foreach ($s in (Get-HerdrWorld).spaces) {
        $number++
        if ($s.folder -and -not $s.machine -and $s.name -ne 'Main') {
            $spaces[(Normalize $s.folder)] = [pscustomobject]@{ Id = [string]$s.id; Number = $number }
        }
    }
    $spaces
}

function Get-SourceCheckout([string]$Id) {
    $s = (Get-HerdrWorld).spaces | Where-Object id -eq $Id | Select-Object -First 1
    if ($s -and -not $s.machine -and $s.folder) { $s.folder }
}

function Close-WorktreeSpace([string]$Id) {
    Invoke-HerdrApp space.close @{ id = $Id; confirmed = $true } | Out-Null
}

function Open-HerdrFolder([string]$dir, [bool]$Linked) {
    $open = Find-SpaceByFolder $dir
    if ($open) { Invoke-HerdrApp space.select @{ id = [string]$open.id } | Out-Null }
    elseif ($Linked) { New-AgentSpace -Folder $dir | Out-Null }
    else { Invoke-HerdrApp space.new @{ name = (Split-Path $dir -Leaf); folder = $dir } | Out-Null }
}
