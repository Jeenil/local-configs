#Requires -Version 7
<#
.SYNOPSIS
    Sets up a new Windows laptop: installs tools, clones repos, applies configs, installs Copilot plugins.

.DESCRIPTION
    Run from PowerShell 7 (pwsh) after cloning this repository. Idempotent; safe to re-run.
    No personal access tokens are used: GitHub uses `gh auth login` (OAuth) and Azure DevOps uses
    Entra ID sign-in through Git Credential Manager.

.PARAMETER PluginRole
    Role(s) passed to infrastructure/agent-plugins/scripts/setup-local.sh (comma-separated).
    Valid: core, delivery, infra, operations, data, billing, interop, coding, apps, security, all.

.PARAMETER SkipInstall
    Skip the winget package installs.

.PARAMETER SkipWork
    Skip cloning the Azure DevOps repositories and installing Copilot plugins.

.PARAMETER InstallWsl
    Also run `wsl --install` (needs admin and a reboot).

.PARAMETER ReposDir
    Where repositories are cloned.
#>
[CmdletBinding()]
param(
    [string]$PluginRole = "infra",
    [switch]$SkipInstall,
    [switch]$SkipWork,
    [switch]$InstallWsl,
    [string]$ReposDir = "C:\repositories"
)

$ErrorActionPreference = "Stop"
$repo = $PSScriptRoot
$failures = @()

$FullName = "Jeenil Patel"
$GitHubEmail = "32281134+Jeenil@users.noreply.github.com"
$ConfigsUrl = "https://github.com/Jeenil/configs.git"
$ConfigsUpstreamUrl = "https://github.com/Zamiell/configs.git"
$ConfigsBranch = "feature/jeenil/gh-token-and-model"
$AzdoOrg = "logixhealth"
$AzdoResourceId = "499b84ac-1321-427f-aa17-267ca6975798"

function Write-Step([string]$Message) { Write-Host "`n==> $Message" -ForegroundColor Cyan }

function Invoke-Safely([string]$Name, [scriptblock]$Action) {
    try {
        & $Action
    } catch {
        Write-Warning "$Name failed: $($_.Exception.Message)"
        $script:failures += $Name
    }
}

function Update-SessionPath {
    $machine = (Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" -Name Path).Path
    $user = (Get-ItemProperty -LiteralPath "HKCU:\Environment" -Name Path -ErrorAction SilentlyContinue).Path
    $env:Path = "$machine;$user"
}

function Copy-IfChanged([string]$Source, [string]$Destination) {
    $parent = Split-Path -Parent $Destination
    if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    if ((Test-Path $Destination) -and ((Get-FileHash $Source).Hash -eq (Get-FileHash $Destination).Hash)) {
        Write-Host "Up to date: $Destination"
        return
    }
    Copy-Item $Source $Destination -Force
    Write-Host "Applied: $Destination"
}

function Install-GitClone([string]$Url, [string]$Path, [string]$Branch) {
    if (Test-Path (Join-Path $Path ".git")) {
        Write-Host "Already cloned: $Path"
        return
    }
    $cloneArgs = @("clone")
    if ($Branch) { $cloneArgs += @("--branch", $Branch) }
    git @cloneArgs $Url $Path
    if ($LASTEXITCODE -ne 0) { throw "git clone failed for $Url" }
}

# ---------
# Preflight
# ---------

Write-Step "Preflight"
if (-not $IsWindows) { throw "This script is for Windows. Use bash/setup-wsl.sh on WSL/Ubuntu." }
if (-not (Test-Path $ReposDir)) { New-Item -ItemType Directory -Path $ReposDir -Force | Out-Null }

# -------------
# Install tools
# -------------

if (-not $SkipInstall) {
    Write-Step "Installing tools with winget"
    $installFailures = & "$repo\windows\install-software.ps1"
    foreach ($name in $installFailures) { $failures += "winget $name" }
    Update-SessionPath

    # Node.js through fnm, matching the WSL setup.
    if (Get-Command fnm -ErrorAction SilentlyContinue) {
        Invoke-Safely "fnm install --lts" {
            fnm install --lts
            if ($LASTEXITCODE -ne 0) { throw "fnm install failed" }
        }
    }

    if ($InstallWsl) {
        Invoke-Safely "wsl --install" { wsl --install }
    }
}

# ---
# Git
# ---

Write-Step "Configuring Git"
Invoke-Safely "git config" {
    git config --global user.name $FullName
    git config --global user.email $GitHubEmail
    git config --global core.autocrlf false
    git config --global core.ignorecase false
    git config --global diff.colorMoved zebra
    git config --global fetch.prune true
    git config --global fetch.pruneTags true
    git config --global pull.rebase true
    git config --global push.autoSetupRemote true
    # Git Credential Manager (bundled with Git for Windows) signs in to Azure DevOps with Entra ID.
    git config --global credential.helper manager
    git config --global credential.https://dev.azure.com.useHttpPath true
    git config --global credential.azreposCredentialType oauth
}

# ------------
# Repositories
# ------------

Write-Step "Cloning repositories into $ReposDir"
Invoke-Safely "clone configs" {
    $configsPath = Join-Path $ReposDir "configs"
    Install-GitClone $ConfigsUrl $configsPath $ConfigsBranch
    if (-not (git -C $configsPath remote | Select-String -SimpleMatch "upstream")) {
        git -C $configsPath remote add upstream $ConfigsUpstreamUrl
    }
    git -C $configsPath config user.name $FullName
    git -C $configsPath config user.email $GitHubEmail
}

$infrastructurePath = Join-Path $ReposDir "infrastructure"
if (-not $SkipWork) {
    Invoke-Safely "clone Azure DevOps repositories" {
        Write-Host "A browser window may open for Entra ID sign-in (Azure CLI and Git Credential Manager)."
        $previousConfigDir = $env:AZURE_CONFIG_DIR
        $env:AZURE_CONFIG_DIR = Join-Path $HOME ".azure-azdo"
        try {
            az account show --output none 2>$null
            if ($LASTEXITCODE -ne 0) {
                az login --allow-no-subscriptions --only-show-errors --output none
                if ($LASTEXITCODE -ne 0) { throw "az login failed" }
            }
            $token = az account get-access-token --resource $AzdoResourceId --query accessToken --output tsv
            if ($LASTEXITCODE -ne 0 -or -not $token) { throw "could not get an Azure DevOps token" }
            $repos = (Invoke-RestMethod -Headers @{ Authorization = "Bearer $token" } `
                    -Uri "https://dev.azure.com/$AzdoOrg/_apis/git/repositories?api-version=7.1").value
        } finally {
            $env:AZURE_CONFIG_DIR = $previousConfigDir
        }
        foreach ($r in $repos | Where-Object { -not $_.isDisabled } | Sort-Object name) {
            $url = "https://dev.azure.com/$AzdoOrg/$([uri]::EscapeDataString($r.project.name))/_git/$($r.name)"
            Invoke-Safely "clone $($r.name)" { Install-GitClone $url (Join-Path $ReposDir $r.name) $null }
        }
    }
}

# -------------
# Apply configs
# -------------

Write-Step "Applying configs"
New-ItemProperty -LiteralPath "HKCU:\Environment" -Name "LOCAL_CONFIGS_PATH" -Value $repo -PropertyType String -Force | Out-Null
$env:LOCAL_CONFIGS_PATH = $repo
New-ItemProperty -LiteralPath "HKCU:\Environment" -Name "REPOSITORIES_DIR" -Value $ReposDir -PropertyType String -Force | Out-Null
$env:REPOSITORIES_DIR = $ReposDir

Invoke-Safely "app settings (editors, Windows Terminal)" {
    & "$repo\windows\apply-app-settings.ps1"
}
Invoke-Safely "PowerShell profile" {
    # $PROFILE is the PowerShell 7 profile because this script requires pwsh.
    Copy-IfChanged "$repo\PowerShell\PowerShell_profile.ps1" $PROFILE.CurrentUserCurrentHost
}
Invoke-Safely "AutoHotkey" {
    $startup = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup"
    Copy-IfChanged "$repo\AutoHotkey\main.ahk" "$startup\main.ahk"
}
Invoke-Safely "Git Bash profile" {
    Copy-IfChanged "$repo\bash\.bash_profile" "$HOME\.bash_profile"
    Copy-IfChanged "$repo\bash\bashrc_local.sh" "$HOME\.bashrc_local.sh"
}
Invoke-Safely "Copilot instructions" {
    Copy-IfChanged "$repo\copilot\copilot-instructions.md" "$HOME\.copilot\copilot-instructions.md"
}

# Windows Terminal, Copilot CLI settings, and hooks come from the shared configs repository.
$gitBash = Join-Path ${env:ProgramFiles} "Git\bin\bash.exe"
Invoke-Safely "Copilot CLI settings" {
    $copyScript = Join-Path $ReposDir "configs\app-settings\copilot-cli\copy.sh"
    if ((Test-Path $copyScript) -and (Test-Path $gitBash)) {
        & $gitBash $copyScript
        if ($LASTEXITCODE -ne 0) { Write-Warning "configs copilot-cli/copy.sh exited with $LASTEXITCODE (it may need PyYAML: uv pip install pyyaml)." }
    }
}

# ---------------------------------------
# Copilot plugins (LogixHealth marketplace)
# ---------------------------------------

if (-not $SkipWork) {
    Write-Step "Installing Copilot plugins (role: $PluginRole)"
    Invoke-Safely "agent-plugins" {
        $setupLocal = Join-Path $infrastructurePath "agent-plugins\scripts\setup-local.sh"
        if (-not (Test-Path $setupLocal)) { throw "Not found: $setupLocal" }
        if (-not (Get-Command copilot -ErrorAction SilentlyContinue)) {
            Write-Warning "The 'copilot' CLI is not on PATH yet; open a new terminal and re-run this script."
        }
        & $gitBash $setupLocal --role $PluginRole --with-instructions
        if ($LASTEXITCODE -ne 0) { throw "setup-local.sh exited with $LASTEXITCODE" }
    }
}

# -----------------
# Authentication
# -----------------

Write-Step "Checking authentication"
foreach ($patVar in "AZDO_PERSONAL_ACCESS_TOKEN", "AZURE_DEVOPS_EXT_PAT") {
    $userPat = (Get-ItemProperty -LiteralPath "HKCU:\Environment" -Name $patVar -ErrorAction SilentlyContinue).$patVar
    $machinePat = (Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" -Name $patVar -ErrorAction SilentlyContinue).$patVar
    if ($userPat -or $machinePat) {
        Write-Warning "$patVar is set. PATs for Azure DevOps are forbidden; remove it (Entra sign-in is used instead)."
    }
}
if (Get-Command gh -ErrorAction SilentlyContinue) {
    gh auth status 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Host "GitHub: not signed in." }
}

# -------
# Summary
# -------

Write-Host "`nDone." -ForegroundColor Green
if ($failures.Count -gt 0) {
    Write-Warning ("These steps failed; fix and re-run: " + ($failures -join ", "))
}
Write-Host @"

Next steps (one time, interactive):
  1. Open a new Windows Terminal tab so PATH and the profile reload.
  2. gh auth login                       # GitHub OAuth. For 'gc' LLM messages use an account with Copilot
                                         # (gh auth switch --user <work-account>).
  3. az login                            # Azure (Entra ID)
  4. copilot                             # sign in to Copilot CLI, then run /plugin list
  5. Restart AutoHotkey (or sign out and in).
"@
