# local-configs

These are my personal configs on top of [Jeenil/configs](https://github.com/Jeenil/configs): a PowerShell 7 profile, editor and terminal settings, AutoHotkey, and setup scripts for Windows and WSL.

## Installation

### Windows (PowerShell 7)

Install PowerShell 7 and Git (`winget install Microsoft.PowerShell Git.Git`), then in `pwsh`:

```powershell
git clone https://github.com/Jeenil/local-configs.git C:\repositories\local-configs
C:\repositories\local-configs\setup.ps1
```

It installs winget (if missing) and the tools, configures Git, clones `configs` and every enabled repository in the `logixhealth` Azure DevOps organization (signing in with Entra ID through the `~/.azure-azdo` Azure CLI profile and Git Credential Manager; no PATs), applies the settings, and installs the Copilot plugins. Use `-SkipWork` to skip the work repositories and plugins.

### WSL (Ubuntu, recommended for development)

After the Windows setup, install Ubuntu from an elevated PowerShell 7 prompt:

```powershell
wsl --install -d Ubuntu
```

Restart if Windows prompts you to, then launch Ubuntu. Install Git and clone this public repository into the WSL filesystem:

```bash
sudo apt-get update
sudo apt-get install --yes git
mkdir -p ~/repositories
git clone https://github.com/Jeenil/local-configs.git ~/repositories/local-configs
bash ~/repositories/local-configs/bash/setup-wsl.sh
```

The WSL setup installs GitHub CLI and prompts for GitHub OAuth sign-in when needed, then uses it to clone private repositories such as `secrets` over HTTPS. When the work setup in `secrets` is present, it also clones every enabled `logixhealth` Azure DevOps repository over HTTPS with Entra ID sign-in. It also copies `C:\Users\<you>\.ssh\id_ed25519` into WSL when that key already exists on Windows. GitHub cannot provide a private SSH key for download; if the key is not on Windows, restore it from a trusted backup. The existing `age`-encrypted secrets can only be decrypted with the original identity key. `C:\Users\<you>\.ssh\id_ed25519` into WSL when that key already exists on Windows. GitHub cannot provide a private SSH key for download; if the key is not on Windows, restore it from a trusted backup. The existing `age`-encrypted secrets can only be decrypted with the original identity key.

After setup, use `gh auth login` if you need to sign in again, and `az login` for Azure.

### Re-running and testing

Both scripts are idempotent: they skip repositories that are already cloned and tools that are already installed, so re-running one only fills in what is missing.

```powershell
# Windows: pull, then re-run without the winget installs.
git -C C:\repositories\local-configs pull
C:\repositories\local-configs\setup.ps1 -SkipInstall
```

```bash
# WSL: pull, then re-run.
git -C ~/repositories/local-configs pull
bash ~/repositories/local-configs/bash/setup-wsl.sh
```

To check the result:

```bash
ls ~/repositories                                   # Expect every enabled logixhealth repository.
git config --global credential.helper               # Expect the ucrt64 git-credential-manager.exe path.
git -C ~/repositories/infrastructure fetch          # Expect no "deprecated path" warning.
AZURE_CONFIG_DIR=~/.azure-azdo /usr/bin/az account show --query user.name --output tsv
```

In Windows Terminal, Ctrl+C copies when text is selected and interrupts the running command otherwise; Ctrl+V pastes.

## Security

- MFA is required on every GitHub and Entra account used here.
- No personal access tokens. GitHub uses `gh auth login`, and Azure DevOps uses Entra sign-in.
- Secrets stay `age`-encrypted in the private `secrets` repository.
- No PHI or PII in this repository, and no direct infrastructure changes.
