#Requires -Version 7

# Get-DotfilesRoot = resolve the checkout that config links must point at: a
# standalone clone of the dotfiles repository at $HOME\Projects\dotfiles. A
# missing clone is created from the canonical repository URL. Overrides are for
# tests: DOTFILES_REPO swaps the source, DOTFILES_HOME the destination.
function Get-DotfilesRoot {
    $clone = if ($env:DOTFILES_HOME) { $env:DOTFILES_HOME } else { Join-Path $HOME 'Projects/dotfiles' }
    $repo = if ($env:DOTFILES_REPO) { $env:DOTFILES_REPO } else { 'https://github.com/excubatio/dotfiles.git' }

    if (-not (Test-Path -LiteralPath $clone)) {
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
            Write-Warning "git not found; cannot clone dotfiles into $clone"
            return $null
        }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $clone) | Out-Null
        Write-Host "==> Cloning dotfiles into $clone..."
        git clone $repo $clone | Out-Host
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Could not clone dotfiles from $repo into $clone"
            return $null
        }
    }
    return $clone
}

# Initialize-DotfilesClone = make sure the standalone dotfiles clone exists
# before config steps run, init its pinned submodules, and record the path in
# $HOME\.dotfiles_path. Orchestrators call this up front so leaf scripts can
# rely on the clone being present.
function Initialize-DotfilesClone {
    $clone = Get-DotfilesRoot
    if (-not $clone) { return }

    git -C $clone submodule update --init --recursive *> $null
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Could not init dotfiles submodules in $clone"
    }
    Set-Content -LiteralPath (Join-Path $HOME '.dotfiles_path') -Value $clone
}

function Expand-HomePath {
    param([Parameter(Mandatory)][string]$Path)
    if ($Path -eq '~') { return $HOME }
    if ($Path.StartsWith('~/') -or $Path.StartsWith('~\')) {
        return (Join-Path $HOME $Path.Substring(2))
    }
    return $Path
}

function Copy-DotfileFile {
    param(
        [Parameter(Mandatory)][string]$RelSrc,
        [Parameter(Mandatory)][string]$Dest
    )
    $destPath = Expand-HomePath $Dest
    if (Test-Path -LiteralPath $destPath) { return }
    $root = Get-DotfilesRoot
    if (-not $root) { return }
    $src = Join-Path $root $RelSrc
    if (-not (Test-Path -LiteralPath $src)) { return }
    $parent = Split-Path -Parent $destPath
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
    Copy-Item -LiteralPath $src -Destination $destPath
}

# Link-DotfileFile = symlink a manifest `link` entry from the clone so pulls
# flow straight through to the machine. An existing non-link destination is
# backed up; an already-correct link is left alone. Symlink creation needs
# admin rights or Developer Mode on Windows; when it fails the file is
# copied instead so provisioning still converges.
function Link-DotfileFile {
    param(
        [Parameter(Mandatory)][string]$RelSrc,
        [Parameter(Mandatory)][string]$Dest
    )
    $destPath = Expand-HomePath $Dest
    $root = Get-DotfilesRoot
    if (-not $root) { return }
    $src = Join-Path $root $RelSrc

    $existing = Get-Item -LiteralPath $destPath -ErrorAction SilentlyContinue
    if ($existing -and ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        if ($existing.Target -contains $src -or $existing.LinkTarget -eq $src) { return }
    } elseif (Test-Path -LiteralPath $destPath) {
        $bak = "$destPath.dotfiles-bak-$(Get-Date -Format 'yyyyMMddHHmmss')"
        Write-Warning "$destPath exists; moving to $bak"
        Move-Item -LiteralPath $destPath -Destination $bak -Force
    }

    $parent = Split-Path -Parent $destPath
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
    try {
        New-Item -ItemType SymbolicLink -Path $destPath -Target $src -Force -ErrorAction Stop | Out-Null
        Write-Host "[INFO] Linked $RelSrc -> $destPath"
    } catch {
        if (-not (Test-Path -LiteralPath $src)) {
            Write-Warning "Dotfiles source missing: $src"
            return
        }
        Copy-Item -LiteralPath $src -Destination $destPath -Force
        Write-Host "[INFO] Copied $RelSrc -> $destPath (symlink failed: $_)"
    }
}

# Prefer LocalAppData for tool configs; Roaming for a few GUI apps.
$script:XdgConfigSkip = @('powershell')

$script:XdgConfigScope = @{
    alacritty = 'Roaming'
    yazi      = 'Roaming'
    pip       = 'Roaming'
    lazygit   = 'Roaming'
    ghostty   = 'Roaming'
    opencode  = 'Roaming'
    uv        = 'Roaming'
    zsh       = 'Local'
    nvim      = 'Local'
    tmux      = 'Local'
    fastfetch = 'Local'
    kitty     = 'Local'
    githooks  = 'Local'
    ohmyposh  = 'Local'
    zellij    = 'Local'
    btop      = 'Local'
}

function Get-XdgConfigPath {
    param([Parameter(Mandatory)][string]$Name)
    $scope = if ($script:XdgConfigScope.ContainsKey($Name)) { $script:XdgConfigScope[$Name] } else { 'Local' }
    $base = if ($scope -eq 'Roaming') { $env:APPDATA } else { $env:LOCALAPPDATA }
    return Join-Path $base $Name
}

function Link-DotfilesXdgConfigDirs {
    $root = Get-DotfilesRoot
    if (-not $root) { return }
    $configDir = Join-Path $root 'config'
    if (-not (Test-Path -LiteralPath $configDir)) { return }

    Get-ChildItem -LiteralPath $configDir -Directory | ForEach-Object {
        $name = $_.Name
        if ($script:XdgConfigSkip -contains $name) { return }
        $srcAbs = $_.FullName
        $target = Get-XdgConfigPath $name

        if ((Test-Path -LiteralPath $target) -and -not ((Get-Item -LiteralPath $target).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            $bak = "$target.dotfiles-bak-$(Get-Date -Format 'yyyyMMddHHmmss')"
            Write-Warning "$target exists; moving to $bak"
            Move-Item -LiteralPath $target -Destination $bak -Force
        }

        $existing = Get-Item -LiteralPath $target -ErrorAction SilentlyContinue
        if ($existing -and ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            if ($existing.Target -contains $srcAbs -or $existing.LinkTarget -eq $srcAbs) { return }
        }

        $parent = Split-Path -Parent $target
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
        try {
            New-Item -ItemType SymbolicLink -Path $target -Target $srcAbs -Force -ErrorAction Stop | Out-Null
            Write-Host "[INFO] Linked config -> $target"
        } catch {
            Copy-Item -Recurse -Force $srcAbs $target
            Write-Host "[INFO] Copied config -> $target (symlink failed: $_)"
        }
    }
}

function Install-DotfilesPowerShellProfile {
    $root = Get-DotfilesRoot
    if (-not $root) { return }
    $src = Join-Path $root 'config/powershell/profile.ps1'
    if (-not (Test-Path -LiteralPath $src)) {
        Write-Warning "Dotfiles PowerShell profile missing: $src"
        return
    }

    $dest = if ($PROFILE -and $PROFILE.CurrentUserAllHosts) {
        $PROFILE.CurrentUserAllHosts
    } else {
        Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell/profile.ps1'
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null

    if ((Test-Path -LiteralPath $dest) -and -not ((Get-Item -LiteralPath $dest).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        $bak = "$dest.dotfiles-bak-$(Get-Date -Format 'yyyyMMddHHmmss')"
        Write-Warning "$dest exists; moving to $bak"
        Move-Item -LiteralPath $dest -Destination $bak -Force
    }

    $existing = Get-Item -LiteralPath $dest -ErrorAction SilentlyContinue
    $linked = $false
    if ($existing -and ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        if ($existing.Target -contains $src -or $existing.LinkTarget -eq $src) {
            $linked = $true
        }
    }
    if (-not $linked) {
        try {
            New-Item -ItemType SymbolicLink -Path $dest -Target $src -Force -ErrorAction Stop | Out-Null
            Write-Host "[INFO] Linked PowerShell profile -> $dest"
        } catch {
            Copy-Item -LiteralPath $src -Destination $dest -Force
            Write-Host "[INFO] Copied PowerShell profile -> $dest (symlink failed: $_)"
        }
    }

    $themeName = if ($env:DOTFILES_THEME) { $env:DOTFILES_THEME } else { 'gruvbox' }
    $theme = Join-Path $env:LOCALAPPDATA "oh-my-posh/themes/$themeName-amro.omp.json"
    if (Test-Path -LiteralPath $theme) {
        if (-not [Environment]::GetEnvironmentVariable('POSH_THEME', 'User')) {
            [Environment]::SetEnvironmentVariable('POSH_THEME', $theme, 'User')
            $env:POSH_THEME = $theme
            Write-Host "[INFO] POSH_THEME -> $theme"
        }
    } else {
        Write-Warning "Oh My Posh theme missing: $theme"
    }
}

function Install-DotfilesFromManifest {
    param([Parameter(Mandatory)][string]$Manifest)
    if (-not (Test-Path -LiteralPath $Manifest)) { return }
    Get-Content -LiteralPath $Manifest | ForEach-Object {
        $line = $_.Trim()
        if (-not $line -or $line.StartsWith('#')) { return }
        $parts = $line -split '\s+', 3
        if ($parts.Count -lt 3) { return }
        if ($parts[0] -eq 'file') {
            Copy-DotfileFile -RelSrc $parts[1] -Dest $parts[2]
        } elseif ($parts[0] -eq 'link') {
            Link-DotfileFile -RelSrc $parts[1] -Dest $parts[2]
        }
    }
}
