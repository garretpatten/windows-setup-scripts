#Requires -Version 7

# Provisioning helpers for garretpatten's project repositories.

# Find-GitBash = locate the bash.exe that ships with Git for Windows. PATH may
# resolve bash to the WSL launcher in System32, which cannot run clone-all.sh
# against Windows paths, so derive Git's own bash from the git location.
function Find-GitBash {
    $git = Get-Command git -ErrorAction SilentlyContinue
    if (-not $git) { return $null }
    $gitRoot = Split-Path -Parent (Split-Path -Parent $git.Source)
    foreach ($rel in @('bin/bash.exe', 'usr/bin/bash.exe')) {
        $candidate = Join-Path $gitRoot $rel
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    return $null
}

# Install-SystemScriptsClone = clone (once) the system-scripts checkout that
# provides git-scripts/clone-all.sh. Overrides are for tests: point
# SYSTEM_SCRIPTS_REPO at a local seed repo, or SYSTEM_SCRIPTS_HOME at a
# pre-seeded checkout to skip cloning entirely.
function Install-SystemScriptsClone {
    $target = if ($env:SYSTEM_SCRIPTS_HOME) { $env:SYSTEM_SCRIPTS_HOME } else { Join-Path $HOME 'Projects/system-scripts' }
    $repo = if ($env:SYSTEM_SCRIPTS_REPO) { $env:SYSTEM_SCRIPTS_REPO } else { 'https://github.com/garretpatten/system-scripts.git' }

    if (Test-Path -LiteralPath $target) { return $true }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
    Write-Host "==> Cloning system-scripts into $target..."
    git clone $repo $target | Out-Host
    return ($LASTEXITCODE -eq 0)
}

# Invoke-CloneAll = ensure the system-scripts checkout exists, then delegate to
# its git-scripts/clone-all.sh: it lists every non-archived GitHub repository
# for the account and clones the ones missing from ~/Projects, so the setup
# scripts never maintain their own repository list. GITHUB_TOKEN (when set)
# unlocks private repositories; clone-all.sh skips what already exists and logs
# failures without aborting the whole run.
function Invoke-CloneAll {
    if (-not (Install-SystemScriptsClone)) {
        Write-Warning 'Could not clone system-scripts; skipping clone-all.'
        return
    }

    $scriptsHome = if ($env:SYSTEM_SCRIPTS_HOME) { $env:SYSTEM_SCRIPTS_HOME } else { Join-Path $HOME 'Projects/system-scripts' }
    $cloneAll = Join-Path $scriptsHome 'git-scripts/clone-all.sh'
    if (-not (Test-Path -LiteralPath $cloneAll)) {
        Write-Warning "$cloneAll not found; skipping clone-all."
        return
    }

    $bash = Find-GitBash
    if (-not $bash) {
        Write-Warning 'Git for Windows bash not found; skipping clone-all.'
        return
    }

    # clone-all.sh prompts for a username when none is set; pin it so
    # provisioning never blocks on an interactive prompt.
    if (-not $env:GITHUB_USERNAME) { $env:GITHUB_USERNAME = 'garretpatten' }
    if (-not $env:PROJECTS_DIR) { $env:PROJECTS_DIR = (Join-Path $HOME 'Projects') -replace '\\', '/' }
    & $bash $cloneAll
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "clone-all.sh exited with $LASTEXITCODE (continuing)"
    }
}
