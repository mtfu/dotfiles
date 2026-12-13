# Shared by remove-worktree.ps1 and prune-worktrees.ps1. Dot-source it.

# Sets the Branch / worktree cell to '-' in every vault Stories.md row naming this branch (and, if the
# cell names a folder, this checkout). Writes LF; git normalizes line endings.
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

function Get-HerdrWorkspace([string]$id) {
    (herdr workspace list | ConvertFrom-Json).result.workspaces | Where-Object workspace_id -eq $id
}

# Removes a linked worktree: through herdr when it is open as a space, otherwise with git.
# Returns an error message, or nothing on success.
function Remove-Checkout([string]$WorkspaceId, [string]$Checkout, [string]$Repo, [switch]$Force) {
    if ($WorkspaceId) {
        $removeArgs = @('worktree', 'remove', '--workspace', $WorkspaceId)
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
    if ($WorkspaceId -and (Get-HerdrWorkspace $WorkspaceId)) { herdr workspace close $WorkspaceId | Out-Null }
    $deadline = (Get-Date).AddSeconds(15)
    while (Test-Path $Checkout) {
        if (Get-ChildItem -Force $Checkout) { return "Folder is not empty, left as is: $Checkout" }
        try { Remove-Item $Checkout } catch {
            if ((Get-Date) -gt $deadline) { Write-Host "Folder still locked; the next new or remove deletes it: $Checkout"; break }
            Start-Sleep -Milliseconds 500
        }
    }
}
