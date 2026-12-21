# local-configs

These are my personal configs on top of [Jeenil/configs](https://github.com/Jeenil/configs): a PowerShell 7 profile, editor and terminal settings, AutoHotkey, and setup scripts for Windows and WSL.

## Installation

### Windows (PowerShell 7)

Install PowerShell 7 and Git (`winget install Microsoft.PowerShell Git.Git`), then in `pwsh`:

```powershell
git clone https://github.com/Jeenil/local-configs.git C:\repositories\local-configs
C:\repositories\local-configs\setup.ps1
```

It installs winget (if missing) and the tools, configures Git, clones `configs` and `infrastructure`, applies the settings, and installs the Copilot plugins. Use `-SkipWork` to skip the work repository and plugins. Then run `gh auth login` and `az login`.

### WSL (Ubuntu)

Copy your SSH key from Windows, then:

```bash
git clone git@github.com:Jeenil/local-configs.git ~/repositories/local-configs
bash ~/repositories/local-configs/bash/setup-wsl.sh
```

## Security

- MFA is required on every GitHub and Entra account used here.
- No personal access tokens. GitHub uses `gh auth login`, and Azure DevOps uses Entra sign-in.
- Secrets stay `age`-encrypted in the private `secrets` repository.
- No PHI or PII in this repository, and no direct infrastructure changes.

canary
