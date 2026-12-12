#Requires -Version 7
$ErrorActionPreference = 'Continue'
$Dir = $PSScriptRoot
. (Join-Path $Dir '../lib/Env.ps1')
. (Join-Path $Dir '../lib/Dotfiles-Install.ps1')

Initialize-DotfilesClone
Link-DotfilesXdgConfigDirs
Install-DotfilesPowerShellProfile
Install-DotfilesFromManifest (Join-Path $Dir 'dotfiles.manifest')
