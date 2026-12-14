# Create or repair the "Main" space and move it to the top: tab 1 "shell" is a shell in ~, tab 2 "tasks" has the agent
# (the first installed one in flow.json) next to nvim on the GTD next actions list. Other tabs are left alone.
# Run it once per PC (pwsh ~\dotfiles\herdr\gui\main.ps1); ctrl-alt-/ and ctrl-alt-\ then jump to its tabs.
. "$PSScriptRoot\app.ps1"
$vault = if ($env:OBSIDIAN_VAULT) { $env:OBSIDIAN_VAULT } else { Join-Path $HOME 'Obsidian-Work' }
$copilotDir = if (Test-Path -LiteralPath $vault -PathType Container) { $vault } else { [Environment]::GetFolderPath('Desktop') }

$main = Find-SpaceByName 'Main'
if (-not $main) {
    $id = [string](Invoke-HerdrApp space.new @{ name = 'Main'; folder = $HOME; tab = 'shell' }).space
} else { $id = [string]$main.id }
Invoke-HerdrApp space.move @{ id = $id; index = 1 } | Out-Null

function Get-MainTab($name) { (Find-SpaceByName 'Main').tabs | Where-Object name -eq $name | Select-Object -First 1 }

if (-not (Get-MainTab shell)) {
    $tab = [string](Invoke-HerdrApp tab.new @{ name = 'shell'; space = $id; folder = $HOME; focus = $false }).tab
    Invoke-HerdrApp tab.move @{ id = $tab; index = 1 } | Out-Null
}
if (-not (Get-MainTab tasks)) {
    $created = Invoke-HerdrApp tab.new @{ name = 'tasks'; space = $id; folder = $copilotDir; argv = @(Get-AgentArgv); focus = $false }
    Invoke-HerdrApp tab.move @{ id = [string]$created.tab; index = 2 } | Out-Null
    $pane = Find-Pane ([string]$created.terminal)
    if ($pane) {
        Invoke-HerdrApp pane.split @{ direction = 'right'; pane = [string]$pane; argv = @('nvim', (Join-Path $vault '01 - Next Actions.md')) } | Out-Null
    }
}

Invoke-HerdrApp space.select @{ id = $id } | Out-Null
Invoke-HerdrApp tab.select @{ id = [string](Get-MainTab tasks).id } | Out-Null
