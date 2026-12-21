# Agent instructions

Windows 11 provisioning scripts under `src/scripts/`: Omarchy-style per-app
install/config scripts, orchestrated by `master.ps1`, `run-install.ps1`, and
`run-config.ps1`. `run-install.ps1` accepts `cli` (CLI-only) or `all` (CLI +
desktop); npm shortcuts are `npm run install:cli`, `npm run install:all`,
`npm run config`, and `npm run all`. Dotfiles are maintained
separately. **Never edit or commit dotfiles content from this repo.** Consume the
standalone clone at `~/Projects/dotfiles` read-only via `Link-DotfilesXdgConfigDirs`
in `config/dotfiles.ps1` (symlinks each `config/<app>/` of the clone under
`%LOCALAPPDATA%` / `%APPDATA%`, except `powershell`, whose `profile.ps1`
`Install-DotfilesPowerShellProfile` symlinks to
`Documents\PowerShell\profile.ps1`) and targeted file copies. The manifest
`src/scripts/config/dotfiles.manifest` carries `link` entries (symlinked from
the clone, copy fallback) and `file` entries (copy-if-missing) — including the
shared `link config/git/gitconfig ~/.gitconfig`, whose per-machine values
(credential helpers, hooks path) live in `~/.gitconfig.local`, managed with
`git config --file` by `config/dev/gitconfig.ps1`. `run-config.ps1`
and `master.ps1` ensure the clone exists (`Initialize-DotfilesClone`) before running config.

## Repository standards

[excubatio/github-standards](https://github.com/excubatio/github-standards) is the
**canonical source of truth** for how every `excubatio` repository must be structured
and maintained: license, security policy, contributing, community files, README
branding, CODEOWNERS, branch protection, pull requests, signed commits, Dependabot,
dependency hygiene, secret hygiene, workflow permissions, action pinning, repository
metadata, CI and quality, and exceptions.

- **Before starting any task**, read the current standards from the source of truth
  rather than from memory or a cached copy — they change over time. The standards index
  is at <https://github.com/excubatio/github-standards#standards-files>; fetch raw
  files from
  `https://raw.githubusercontent.com/excubatio/github-standards/master/<standard>.md`
  (via web fetch, `curl`, or `gh api`) and read every standard relevant to the task.
- **While working**, apply the standards to every change: workflows, dependency files,
  community files, repository metadata, and commit practices must conform to the
  standards as they exist at the time of the change.
- **When you detect drift** — this repository lagging behind a standard that changed —
  bring the repository back in line as part of normal work and call it out in your
  summary. If an update would be large or ambiguous, propose it instead of applying it
  silently.
- **Before finishing**, confirm the work satisfies the
  [verification](https://github.com/excubatio/github-standards/blob/master/verification.md)
  standard and that local checks pass.
- For a full compliance review, use the `github-audit` skill, which audits a repository
  against these standards and reports numbered findings.

## Dotfiles clone

Configuration comes from a standalone clone of
[excubatio/dotfiles](https://github.com/excubatio/dotfiles) at
`~/Projects/dotfiles` — there is no submodule. `Get-DotfilesRoot` in
`src/scripts/lib/Dotfiles-Install.ps1` resolves the clone (cloning it from the
canonical URL when missing; `DOTFILES_HOME` / `DOTFILES_REPO` override the
destination / source for tests), and `Initialize-DotfilesClone` inits the clone's
pinned submodules and records its path in `~/.dotfiles_path`. The clone tracks the
default branch rather than a pinned commit. Never edit files inside the clone from
this repository.

If a dotfiles change is needed, make it in the `dotfiles` repository and push it,
then pull the clone (`git -C ~/Projects/dotfiles pull`) on the machine.

`install/dev/projects.ps1` delegates to `git-scripts/clone-all.sh` from
[excubatio/system-scripts](https://github.com/excubatio/system-scripts)
(cloned on demand to `~/Projects/system-scripts`, run with Git for Windows' bash,
`GITHUB_USERNAME` pinned to `excubatio`; `GITHUB_TOKEN` unlocks private
repositories) to clone every non-archived repository into `~/Projects`.

## Before you finish

**Do not consider PowerShell or workflow work complete until PSScriptAnalyzer
passes the same way local CI helpers expect.**

From the repository root:

```powershell
pwsh ./scripts/check-pssa.ps1
```

That runs PSScriptAnalyzer on **changed** `*.ps1` files vs `origin/master`, using
`PSScriptAnalyzerSettings.psd1` (excludes progress-output and naming rules that do not
fit Omarchy-style provisioning scripts).

To lint all setup scripts locally:

```powershell
Install-Module PSScriptAnalyzer -Scope CurrentUser -Force
Invoke-ScriptAnalyzer -Path src/scripts -Recurse -Settings ./PSScriptAnalyzerSettings.psd1
```

### PowerShell conventions

- Leaf scripts under `install/` and `config/` should be plain commands; avoid
  heavy wrapper functions when a direct winget/call works.
- Orchestrators (`master.ps1`, `*/all.ps1`) dot-source `lib/Env.ps1`, `lib/Run.ps1`,
  and any other `lib/*.ps1` they need.
- Prefer `try` / `catch` with continue warnings over aborting the whole run.
- Best-effort provisioning: leaf failures should not stop the orchestrator
  (`Invoke-SetupScript` catches and continues).

### Other CI linters

`.github/workflows/quality-checks.yaml` runs Prettier, markdownlint, and yamllint on
pull requests (ShellCheck disabled — this repo is PowerShell). Prettier and
markdownlint are installed via `npm ci`; yamllint is a Python tool. Run the
relevant tools when you touch those file types:

```bash
npm ci
npx prettier --check .
npx markdownlint --ignore node_modules '**/*.md'
yamllint .
```

### Test workflow

`.github/workflows/test-runner.yaml` runs four jobs on `windows-latest`:

- `test-cli`: `run-install.ps1 cli` → `scripts/validate-installs-cli.ps1`
- `test-config`: `run-config.ps1` → `scripts/validate-config-only.ps1`
- `test-full`: `run-install.ps1 all` → `scripts/validate-installs.ps1`
- `test-master`: `master.ps1` → `scripts/validate.ps1` (full installs + config)

Windows UI settings scripts no-op without an interactive desktop session / in CI.
Docker Desktop checks are soft in CI when Docker is unavailable.

## Layout

| Path                                                        | Role                                                    |
| ----------------------------------------------------------- | ------------------------------------------------------- |
| `src/scripts/lib/Env.ps1`                                   | `PROJECT_ROOT`, `TEMP_DIR`                              |
| `src/scripts/lib/Run.ps1`                                   | `Invoke-SetupScript` helper                             |
| `src/scripts/lib/Windows-Session.ps1`                       | Skip UI config when not on a desktop session            |
| `src/scripts/lib/Dotfiles-Install.ps1`                      | Dotfiles clone resolution + config link/copy helpers    |
| `src/scripts/lib/Projects.ps1`                              | `clone-all.sh` delegation (system-scripts)              |
| `src/scripts/install/all.ps1`                               | Full install orchestrator (`--cli` for CLI-only)        |
| `src/scripts/install/cli.ps1`                               | Wrapper that runs `install/all.ps1 --cli`               |
| `src/scripts/install/packages/*.packages`                   | Winget package ID lists (one per line)                  |
| `src/scripts/install/packages/third-party-cli.packages`     | Docker Desktop (optional) for CLI install               |
| `src/scripts/install/packages/third-party-desktop.packages` | Brave / Bruno / Signal for full install                 |
| `src/scripts/install/apps/pass-cli.ps1`                     | Proton Pass CLI binary install                          |
| `src/scripts/lib/Winget-Packages.ps1`                       | `Install-WingetPackagesFromFile` helper                 |
| `src/scripts/install/`                                      | `packages/`, `apps/`, `dev/`, `shell/`, `post-install/` |
| `src/scripts/config/<category>/`                            | Dotfiles / Windows / firewall config + `all.ps1`        |
| `scripts/lib/Validate-InstallsSections.ps1`                 | Shared install validation sections                      |
| `scripts/lib/Validate-ConfigSections.ps1`                   | Shared config validation sections                       |
| `scripts/validate-installs-cli.ps1`                         | Validate CLI-only install outcomes                      |
| `scripts/validate-installs.ps1`                             | Validate full install outcomes                          |
| `scripts/validate-config-only.ps1`                          | Validate config-only outcomes                           |
| `scripts/validate-config.ps1`                               | Validate config after full install/master               |

## Commits

Only commit when the user asks. Do not commit secrets.

## GitHub Actions

Whenever a GitHub workflow is added, all GitHub Action pins in that workflow
should be updated to point to the full-length commit SHA of the most recent
release.
