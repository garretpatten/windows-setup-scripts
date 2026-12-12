#Requires -Version 7
$ErrorActionPreference = 'Continue'
$Dir = $PSScriptRoot
. (Join-Path $Dir '../../lib/Dotfiles-Install.ps1')

$root = Get-DotfilesRoot
if (-not $root) { return }
$homeDot = Join-Path $root 'home'
foreach ($name in @('.tmux.conf', '.zshrc', '.bashrc', '.vimrc')) {
    $src = Join-Path $homeDot $name
    $dst = Join-Path $HOME $name
    if ((Test-Path $src) -and -not (Test-Path $dst)) {
        Copy-Item $src $dst
    }
}
