# TUI adapter for the shared popup scripts.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\shared\worktree-common.ps1"

function Done([string]$Message) {
    if ($Message) { Write-Host $Message }
    Read-Host 'Press Enter to close' | Out-Null
    exit
}

function Get-WorktreeSpaces {
    $spaces = @{}
    $list = herdr workspace list | ConvertFrom-Json
    if ($LASTEXITCODE -or $list.error) { throw 'Cannot list TUI workspaces.' }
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
    if ($LASTEXITCODE) { throw 'Cannot close TUI workspace.' }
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
