#Requires -Version 7
<#
.SYNOPSIS
    Installs the Windows tool set with winget. Idempotent; safe to run on its own.

.OUTPUTS
    The IDs of packages that failed to install (empty when everything succeeded).
#>
$ErrorActionPreference = "Stop"

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Host "winget is missing; installing App Installer."
    try {
        # App Installer is what ships winget. This works without admin on Windows 10/11 desktops.
        $bundle = Join-Path $env:TEMP "Microsoft.DesktopAppInstaller.msixbundle"
        Invoke-WebRequest -Uri "https://aka.ms/getwinget" -OutFile $bundle
        Add-AppxPackage -Path $bundle
        Remove-Item $bundle -ErrorAction SilentlyContinue
    } catch {
        Write-Warning "App Installer failed ($($_.Exception.Message)); trying winget-install."
        # https://github.com/asheroto/winget-install (needs an elevated session)
        Install-Script winget-install -Force
        winget-install -Force
    }
    $machinePath = (Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" -Name Path).Path
    $userPath = (Get-ItemProperty -LiteralPath "HKCU:\Environment" -Name Path -ErrorAction SilentlyContinue).Path
    $env:Path = "$machinePath;$userPath;$env:LOCALAPPDATA\Microsoft\WindowsApps"
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        throw "winget is still unavailable. Install 'App Installer' from the Microsoft Store, open a new terminal, and re-run."
    }
}

$packages = @(
    # Core
    "Git.Git",
    "GitHub.cli",
    "Microsoft.PowerShell",
    "Microsoft.WindowsTerminal",
    "JanDeDobbeleer.OhMyPosh",
    # Editors
    "Microsoft.VisualStudioCode",
    "VSCodium.VSCodium",
    # Languages and runtimes
    "Schniz.fnm",
    "Oven-sh.Bun",
    "astral-sh.uv",
    "Python.Python.3.13",
    # Cloud and infrastructure
    "Microsoft.AzureCLI",
    "Microsoft.Azure.Kubelogin",
    "Hashicorp.Terraform",
    "Kubernetes.kubectl",
    "Helm.Helm",
    "Pulumi.Pulumi",
    # Command-line quality of life
    "BurntSushi.ripgrep.MSVC",
    "jqlang.jq",
    "junegunn.fzf",
    "ajeetdsouza.zoxide",
    # AI
    "GitHub.Copilot",
    # Keyboard remapping
    "AutoHotkey.AutoHotkey"
)

$failed = @()
foreach ($id in $packages) {
    winget list --accept-source-agreements --exact --id $id | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Already installed: $id"
        continue
    }
    # "--exact" stops winget from installing a different package that merely matches the search.
    winget install --accept-source-agreements --accept-package-agreements --silent --exact --id $id | Out-Host
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Installed: $id"
    } else {
        Write-Warning "winget install failed for $id"
        $failed += $id
    }
}

return $failed
