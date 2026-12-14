# Shared by the workspace-layout and worktree-copilot plugins (dot-sourced).

. "$HOME\dotfiles\herdr\shared\worktree-common.ps1"

# Plugin hooks have no visible output, so they log here.
function Write-PluginLog([string]$Message) {
    $log = Join-Path $env:LOCALAPPDATA 'herdr-plugins.log'
    Add-Content -Path $log -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$PID] $Message"
}

# Start the first installed agent from flow.json.
# Returns the agent name; throws if it never starts.
function Start-TuiAgent([string]$Herdr, [string]$Pane, [string]$Source, [string]$Task) {
    # Agent names must match [a-z][a-z0-9_-]{0,31} and be unique among live agents.
    $slug = ($Source.ToLower() -replace '[^a-z0-9_-]+', '-').Trim('-')
    if (-not $slug) { $slug = 'space' }
    $base = ('cp-' + $slug).Substring(0, [Math]::Min(29, 3 + $slug.Length)).TrimEnd('-')
    $name = $base
    # agent list omits names; agent get resolves a live name, so success means it is taken.
    for ($i = 2; $null -ne (& $Herdr agent get $name 2>$null); $i++) { $name = "$base-$i" }

    # agent start refuses a pane whose shell isn't at its prompt yet; wait for the starship prompt instead of guessing.
    & $Herdr pane wait-output $Pane --match ([string][char]0x276F) --timeout 15000 | Out-Null

    $argv = @(Get-AgentArgv $Task)
    $startArgs = @('agent', 'start', $name, '--kind', $argv[0], '--pane', $Pane)
    if ($argv.Count -gt 1) { $startArgs += @('--') + $argv[1..($argv.Count - 1)] }
    for ($attempt = 1; $attempt -le 20; $attempt++) {
        $output = & $Herdr @startArgs 2>&1
        if ($LASTEXITCODE -eq 0) { return $name }
        # A start can launch the agent yet report failure; the retry then finds our own agent in this pane.
        if ("$output" -match 'agent_name_taken' -and "$output" -match "pane_id=$([regex]::Escape($Pane))\s") { return $name }
        Write-PluginLog "agent start attempt $attempt for $Pane failed: $output"
        Start-Sleep -Milliseconds 500
    }
    throw "agent start failed for $Pane`: $output"
}

# The name exists only so the plugins can address the agent; clear it so the sidebar shows "copilot" like any other.
function Clear-TuiAgentName([string]$Herdr, [string]$Pane) {
    $output = & $Herdr agent rename $Pane --clear 2>&1
    if ($LASTEXITCODE -ne 0) { Write-PluginLog "agent rename --clear for $Pane failed: $output" }
}
