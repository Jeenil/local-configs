#Requires -Version 7
<#
.SYNOPSIS
    Applies app-settings/ to their live Windows locations. Idempotent; safe to run on its own.
#>
param(
    [switch]$SkipExtensions
)

$ErrorActionPreference = "Stop"
$source = Join-Path (Split-Path -Parent $PSScriptRoot) "app-settings"

function Copy-IfChanged([string]$From, [string]$To) {
    $parent = Split-Path -Parent $To
    if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    if ((Test-Path $To) -and ((Get-FileHash $From).Hash -eq (Get-FileHash $To).Hash)) {
        Write-Host "Up to date: $To"
        return
    }
    # Keep the first existing file as a backup so a hand-tuned config is never lost.
    if ((Test-Path $To) -and -not (Test-Path "$To.bak")) { Copy-Item $To "$To.bak" }
    Copy-Item $From $To -Force
    Write-Host "Applied: $To"
}

# Visual Studio Code and VSCodium share the same settings.
foreach ($editor in "Code", "Codium") {
    Copy-IfChanged "$source\vscode\settings.json" "$env:APPDATA\$editor\User\settings.json"
}

# Extensions install through the "code" CLI only (VSCodium uses a different marketplace).
if (-not $SkipExtensions) {
    $codeCli = Get-Command code -ErrorAction SilentlyContinue
    if ($codeCli) {
        $installed = (& code --list-extensions) | ForEach-Object { $_.ToLowerInvariant() }
        foreach ($extension in Get-Content "$source\vscode\extensions.txt") {
            if (-not $extension.Trim()) { continue }
            if ($installed -contains $extension.Trim().ToLowerInvariant()) { continue }
            & code --install-extension $extension.Trim() --force | Out-Host
        }
    } else {
        Write-Warning "The 'code' CLI is not on PATH yet; open a new terminal and re-run to install extensions."
    }
}

Copy-IfChanged "$source\windows-terminal\settings.json" `
    "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
