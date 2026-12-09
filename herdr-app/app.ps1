# Helpers for the herdr app (herdr-app, on herdr-core) port of ..\herdr. Dot-source it.
# The app has no popups: keys.json opens a script with terminal.open in a new tab of the focused space,
# so the script's own tab tells it which space you were in, and its starting folder is the folder of the
# terminal you were in (the TUI's HERDR_ACTIVE_PANE_CWD). Scripts close their own tab when done.
$ErrorActionPreference = 'Stop'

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

# The TUI popup's "Press Enter to close", then the tab goes (the shell would otherwise stay open).
function Done([string]$Message) {
    if ($Message) { Write-Host $Message }
    Read-Host 'Press Enter to close' | Out-Null
    Close-OwnTab
    exit
}

function Normalize([string]$Path) { $Path.Replace('\\?\', '').Replace('/', '\').TrimEnd('\').ToLowerInvariant() }

function Find-SpaceByFolder([string]$Folder) {
    (Get-HerdrWorld).spaces | Where-Object { $_.folder -and (Normalize $_.folder) -eq (Normalize $Folder) } |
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

# The TUI's workspace-layout + worktree-copilot plugins in one call (the app has no event hooks):
# a space with Copilot left (zoomed) and nvim right. -TaskFile is renamed to .started.md and handed to
# Copilot with -i, as worktree-copilot did, so a reopen doesn't repeat it.
function New-AgentSpace([string]$Name, [string]$Folder, [string]$TaskFile, [switch]$NoCopilot) {
    $argv = @('copilot')
    if ($TaskFile) {
        $started = $TaskFile -replace '\.md$', '.started.md'
        Move-Item -Force $TaskFile $started
        $argv += '-i', "Read the task in $started and do it."
    }
    $spaceArgs = @{ name = $Name; folder = $Folder; focus = $true }
    if (-not $NoCopilot) { $spaceArgs.argv = $argv }
    $created = Invoke-HerdrApp space.new $spaceArgs
    $pane = Find-Pane ([string]$created.terminal)
    if ($pane) {
        Invoke-HerdrApp pane.split @{ direction = 'right'; pane = [string]$pane; argv = @('nvim') } | Out-Null
        Invoke-HerdrApp pane.zoom @{ pane = [string]$pane } | Out-Null
    }
    $created
}

function Get-TaskDir {
    $dir = Join-Path $env:LOCALAPPDATA 'herdr-worktree-tasks'
    New-Item -ItemType Directory -Force $dir | Out-Null
    $dir
}

function Get-BranchSlug([string]$Branch) { ($Branch.ToLowerInvariant() -replace '[^a-z0-9_-]+', '-').Trim('-') }

# Copy of the TUI's remove-worktree.ps1 Clear-StoryBranch: the story viewer relies on the Branch cell
# turning '-' when a worktree is removed with a merged branch.
function Clear-StoryBranch([string]$branch, [string]$checkout) {
    $vault = if ($env:OBSIDIAN_VAULT) { $env:OBSIDIAN_VAULT } else { Join-Path $HOME 'Obsidian-Work' }
    $ai = Join-Path $vault 'AI'
    if (-not (Test-Path $ai)) { return }
    $norm = { param($p) $p.Trim().TrimEnd('\', '/').Replace('/', '\') }
    $target = & $norm $checkout
    foreach ($file in Get-ChildItem $ai -Recurse -Filter 'Stories.md') {
        $lines = [IO.File]::ReadAllLines($file.FullName)
        $changed = @()
        for ($i = 0; $i -lt $lines.Length; $i++) {
            $m = [regex]::Match($lines[$i], '^(\|.*\|\s*)([^|]*?)(\s*\|\s*)$')
            if (-not $m.Success) { continue }
            $ticks = @([regex]::Matches($m.Groups[2].Value, '`([^`]+)`') | ForEach-Object { $_.Groups[1].Value })
            if (-not $ticks -or $ticks[0] -ne $branch) { continue }
            $paths = @($ticks | Select-Object -Skip 1 | Where-Object { $_ -match '^[A-Za-z]:[\\/]' })
            if ($paths -and -not ($paths | Where-Object { (& $norm $_) -ieq $target })) { continue }
            $lines[$i] = $m.Groups[1].Value + '-' + $m.Groups[3].Value
            $changed += ($lines[$i] -split '\|')[2].Trim()
        }
        if (-not $changed) { continue }
        [IO.File]::WriteAllText($file.FullName, ($lines -join "`n") + "`n")
        $changed | ForEach-Object { Write-Host "Cleared Branch in $($file.Directory.Name)/Stories.md: $_" }
    }
}
