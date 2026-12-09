# Reopen a closed space: pick a folder zoxide knows. keys.json alt-shift-o opens this in a new tab.
# A folder that already has a space is focused; a linked worktree gets the Copilot + nvim layout
# (new-agent-space.ps1), any other folder a plain space.
. "$PSScriptRoot\app.ps1"

$dir = zoxide query --list | fzf --prompt 'open space> ' --reverse
if (-not $dir) { Close-OwnTab; exit }

$open = Find-SpaceByFolder $dir
if ($open) {
    Invoke-HerdrApp space.select @{ id = [string]$open.id } | Out-Null
    Close-OwnTab; exit
}

$gitDir = git -C $dir rev-parse --path-format=absolute --git-dir 2>$null
$common = git -C $dir rev-parse --path-format=absolute --git-common-dir 2>$null
$name = (Split-Path $dir -Leaf) -replace '^wt-', ''
try {
    if ($gitDir -and $gitDir -ne $common) {
        New-AgentSpace -Name $name -Folder $dir | Out-Null
    } else {
        Invoke-HerdrApp space.new @{ name = $name; folder = $dir } | Out-Null
    }
} catch { Done "Open failed: $_" }
Close-OwnTab
