# local-configs

Personal shell, PowerShell, and keyboard configurations, with setup scripts for Windows and WSL.

## Installation

### WSL (Ubuntu)

This is a personal setup. The WSL script expects the owner's SSH key and private repositories (`secrets`), and it loads work-specific settings from `secrets/work/` only if that folder exists. To reuse it, replace the constants at the top of `bash/setup-wsl.sh` and the repository names it clones.

On a fresh WSL install, this repository can be private, so the script cannot be downloaded anonymously. Copy the SSH key from Windows, then clone this repository and run the script:

```bash
mkdir -p ~/.ssh
cp /mnt/c/Users/<windows-username>/.ssh/id_ed25519* ~/.ssh/
chmod 600 ~/.ssh/id_ed25519
ssh-keyscan github.com >> ~/.ssh/known_hosts
mkdir -p ~/repositories
git clone git@github.com:Jeenil/local-configs.git ~/repositories/local-configs
bash ~/repositories/local-configs/bash/setup-wsl.sh
```

The script clones the other repositories, decrypts the secrets, runs the optional work setup from the private `secrets` repository, and installs all tools. It clones the [Jeenil/configs](https://github.com/Jeenil/configs) fork on the branch named in `bash/setup-wsl.sh`. Open a new shell when it finishes.

The script commits to GitHub repositories with the GitHub no-reply email, because the `gc` command in the fork rejects other addresses. In non-GitHub (work) repositories, `gc` switches the repository to your work identity automatically.

### Windows (PowerShell 7)

On a new device or machine, install [PowerShell 7](https://learn.microsoft.com/en-us/powershell/scripting/install/installing-powershell-on-windows) and Git (`winget install Microsoft.PowerShell Git.Git`), then in `pwsh`:

```powershell
Set-ExecutionPolicy RemoteSigned -Scope CurrentUser
git clone https://github.com/Jeenil/local-configs.git C:\repositories\local-configs
cd C:\repositories\local-configs
.\setup.ps1
```

The script is idempotent and keeps going when a step fails, listing failures at the end. It:

1. Runs `windows/install-software.ps1`, which installs winget first if it is missing, then these tools (Git, GitHub CLI, PowerShell, Windows Terminal, oh-my-posh, VS Code, VSCodium, fnm, Bun, uv, Python, Azure CLI, kubelogin, Terraform, kubectl, Helm, Pulumi, ripgrep, jq, fzf, zoxide, Copilot CLI, AutoHotkey).
2. Configures Git (identity, rebase on pull, Git Credential Manager for Entra ID sign-in to Azure DevOps).
3. Clones [Jeenil/configs](https://github.com/Jeenil/configs) and the Azure DevOps `infrastructure` repository into `C:\repositories`.
4. Applies the app settings (VS Code and VSCodium settings, VS Code extensions, Windows Terminal), PowerShell profile, AutoHotkey script, Git Bash profile, and Copilot instructions, plus the shared Copilot CLI settings from `configs`. Existing files are backed up once as `<name>.bak`.
5. Runs `infrastructure/agent-plugins/scripts/setup-local.sh` to register the LogixHealth plugin marketplace and install the role's plugins with the shared instructions.

Options: `-PluginRole <role>` (default `infra`; see `agent-plugins/README.md`), `-SkipInstall`, `-SkipWork`, `-InstallWsl`, `-ReposDir <path>`.

No personal access tokens are used. After the script, sign in once: `gh auth login`, `az login`, and `$env:AZURE_CONFIG_DIR = "$HOME\.azure-azdo"; az login` for Azure DevOps REST calls. The `gc` command's LLM commit messages need the active `gh` account to have Copilot access (`gh auth switch --user <account>`).

## Security

- **MFA everywhere.** Multi-factor authentication is required on every GitHub account used here and on the Entra ID account used for Azure DevOps. Do not set up a machine with an account that lacks it.
- **No personal access tokens.** GitHub uses OAuth through `gh auth login`. Azure DevOps uses Entra ID sign-in (Git Credential Manager for Git, `az account get-access-token` for REST calls). The PowerShell profile and `copilot/copilot-instructions.md` flag `AZDO_PERSONAL_ACCESS_TOKEN` and `AZURE_DEVOPS_EXT_PAT`, and `setup.ps1` warns if either is set. The Copilot API also rejects PATs, so `gc` ignores them.
- **Secrets stay encrypted.** API keys live in the private `secrets` repository as `.env.age`, encrypted with `age` to the owner's SSH key and decrypted to `~/.env` (mode 600) only on the owner's machines. Nothing secret is committed here.
- **Separate accounts.** Open pull requests as your normal account, never an admin or service account.
- **No patient data.** Never put PHI or PII in this repository, in commit messages, or in prompts. `gc` sends the staged diff to the Copilot API, so review what you stage.
- **No direct infrastructure changes.** The profile has no `terraform apply` alias; changes reach real environments through pipelines and Flux only.

## Contents

- **`bash/`** — Git Bash profile that loads shell config from [Jeenil/configs](https://github.com/Jeenil/configs), plus local PATH and alias overrides
- **`windows/`** — `install-software.ps1` (bootstraps winget if missing, then installs the package list) and `apply-app-settings.ps1` (editor settings, extensions, Windows Terminal), both run by `setup.ps1`
- **`PowerShell/`** — PowerShell 7 profile with Git (including LLM commit messages in `gc`), kubectl, and Terraform aliases, plus Entra helpers
- **`AutoHotkey/`** — Windows keyboard remapping and app-launch shortcuts
- **`app-settings/`** — Live-config sources: `vscode/` (settings and extension list, shared by VS Code and VSCodium) and `windows-terminal/` (PowerShell 7 default). Applied by `windows/apply-app-settings.ps1`
- **`.vscode/`** — Editor settings and recommended extensions for working in this repository
- **`copilot/`** — Personal GitHub Copilot instructions for every repository. `bash/setup-wsl.sh` links `copilot-instructions.md` to `~/.copilot/`

## Related

- [Jeenil/configs](https://github.com/Jeenil/configs) — Bash configs sourced by the `.bash_profile` here
- [sillydodo.net](https://sillydodo.net) — Personal portfolio
