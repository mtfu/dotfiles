param([ValidateSet('gui','tui')][string]$Client = 'gui')
if ($Client -eq 'tui') { . "$PSScriptRoot\..\tui\tui.ps1" }
else { . "$PSScriptRoot\..\gui\app.ps1" }

$dir = zoxide query --list | fzf --prompt 'open space> ' --reverse
if (-not $dir) { return }
$gitDir = git -C $dir rev-parse --path-format=absolute --git-dir 2>$null
$common = git -C $dir rev-parse --path-format=absolute --git-common-dir 2>$null
try { Open-HerdrFolder $dir ($gitDir -and $gitDir -ne $common) }
catch { Done "Open failed: $_" }
