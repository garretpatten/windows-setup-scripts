#Requires -Version 7
$ErrorActionPreference = 'Continue'

# Machine-local Git config. The shared ~/.gitconfig is a link (or, where
# symlink creation fails, a copy) into the dotfiles clone (manifest entry
# `link config/git/gitconfig ~/.gitconfig`), whose last section includes
# ~/.gitconfig.local — a missing include file is silently ignored by git.
# Per-machine values (credential helpers, core.hooksPath) are written here
# with `git config --file ~/.gitconfig.local` so global writes never dirty
# the clone. Shared values (user.email/user.name, http.postBuffer, pack.window,
# pull.rebase, init.defaultBranch) live in the tracked config.

# The include must resolve even on a first run before anything is written.
$gitconfigLocal = Join-Path $HOME '.gitconfig.local'
if (-not (Test-Path -LiteralPath $gitconfigLocal)) {
    New-Item -ItemType File -Path $gitconfigLocal -Force | Out-Null
}

# Git for Windows ships with Git Credential Manager.
try {
    git config --file $gitconfigLocal credential.helper manager
} catch {
    Write-Warning "credential.helper set failed: $_"
}

# Shared Git pre-commit hook (linked by config/dotfiles.ps1). The write goes
# to the local file; the read follows the include chain (--includes —
# `git config --global` does not follow include.path on its own), so "only
# set if unset" stays true across re-runs.
try {
    $hooks = git config --global --includes --get core.hooksPath 2>$null
    if (-not $hooks) {
        $hooksPath = Join-Path $env:LOCALAPPDATA 'githooks'
        git config --file $gitconfigLocal core.hooksPath $hooksPath
    }
} catch {
    Write-Warning "hooksPath set failed: $_"
}
