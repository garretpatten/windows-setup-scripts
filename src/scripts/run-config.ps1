#Requires -Version 7
$ErrorActionPreference = 'Continue'
$Dir = $PSScriptRoot
. (Join-Path $Dir 'lib/Env.ps1')
. (Join-Path $Dir 'lib/Run.ps1')
. (Join-Path $Dir 'lib/Dotfiles-Install.ps1')

Initialize-DotfilesClone
Invoke-SetupScript (Join-Path $Dir 'config/all.ps1')
