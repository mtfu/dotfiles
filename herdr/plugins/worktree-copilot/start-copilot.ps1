# herdr event hook: start Copilot CLI in the root pane of a new worktree workspace.
# If a task is waiting in %LOCALAPPDATA%\herdr-worktree-tasks\<branch-slug>.md
# (written by whoever created the worktree), hand it to the agent.

# Not 'Stop': Windows PowerShell turns redirected native stderr into a terminating error under it.
$ErrorActionPreference = 'Continue'

$herdr = if ($env:HERDR_BIN_PATH) { $env:HERDR_BIN_PATH } else { 'herdr' }
. "$PSScriptRoot\..\copilot-agent.ps1"

function Log([string]$message) {
    Write-PluginLog "worktree-copilot: $message"
}

trap {
    Log "ERROR $_"
    exit 1
}


# --- Read the event ---

$payload = $env:HERDR_PLUGIN_EVENT_JSON | ConvertFrom-Json
if ($payload.PSObject.Properties['data']) {
    $payload = $payload.data
}

$workspaceId = $payload.workspace.workspace_id
Log "workspace $workspaceId branch '$($payload.worktree.branch)' already_open=$($payload.already_open)"

if ($payload.already_open) {
    Log 'skip, already open'
    exit 0
}


# --- Pick the pane ---

$panes = (& $herdr pane list --workspace $workspaceId | ConvertFrom-Json).result.panes

$agentPanes = $panes | Where-Object agent
if ($agentPanes) {
    Log "skip, a pane already has an agent ($($agentPanes.pane_id -join ', '))"
    exit 0
}

$paneId = ($panes | Select-Object -First 1).pane_id
if (-not $paneId) {
    throw "No pane in workspace $workspaceId"
}


# --- Start Copilot, with the task if one is waiting ---
# The task goes in as Copilot's -i prompt, which Copilot runs once it has finished loading;
# no waiting for idle and pressing Enter. The prompt only points at the file, so no task
# text goes through shell quoting. The file is renamed first so reopening the worktree
# doesn't run it again.

$source = if ($payload.worktree.branch) {
    $payload.worktree.branch
} else {
    Split-Path $payload.worktree.path -Leaf
}

# The task file is named by this slug (same rule as the agent name).
$slug = ($source.ToLower() -replace '[^a-z0-9_-]+', '-').Trim('-')
$task = Join-Path $env:LOCALAPPDATA "herdr-worktree-tasks\$slug.md"

if (-not (Test-Path $task)) {
    Log "started agent $(Start-CopilotAgent $herdr $paneId $source) in $paneId"
    Log "no task file $task"
    Clear-CopilotAgentName $herdr $paneId
    exit 0
}

$startedTask = [IO.Path]::ChangeExtension($task, '.started.md')
Move-Item $task $startedTask -Force

try {
    $name = Start-CopilotAgent $herdr $paneId $source @('-i', "Read the task in $startedTask and do it.")
} catch {
    throw "$_; task in $startedTask"
}

Log "started agent $name in $paneId with $startedTask"
Clear-CopilotAgentName $herdr $paneId
