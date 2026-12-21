# PowerShell profile

`setup.ps1` copies `PowerShell_profile.ps1` to your PowerShell 7 `$PROFILE` and sets the
`LOCAL_CONFIGS_PATH` user environment variable. The profile then loads `profile_remote.ps1` from this
clone, so a `git pull` here is the whole update process (run `reload` in a session to pick it up).

## What it provides

- **History search**: PSReadLine prediction, Up/Down arrow history search.
- **Navigation**: `r` (repositories directory), `..`, `...`, `ll`.
- **Git**: `gs`, `ga`, `gaa`, `gc`, `gca`, `gp`, `gu`, `gl`.
- **Kubernetes** (if `kubectl` is installed): `k`, `kgp`, `kgd`, `kdp`.
- **Terraform** (if installed): `tf`, `ti`, `tp`. There is deliberately no apply alias: changes reach real
  environments through pipelines only.
- **Prompt**: oh-my-posh (if installed).
- **Work additions**: dot-sources `secrets\work\profile_work.ps1` from the repositories directory if it exists.

## `gc` commit messages

`gc` stages everything and commits. With no arguments it asks an LLM (GitHub Copilot API) for a
conventional-commit message from the staged diff; with arguments it uses them as the message.

- It uses the OAuth token of the active `gh` account (`gh auth token`). Personal access tokens are
  ignored because the Copilot API rejects them.
- The account must have Copilot access. If the active account is a free-tier one, it falls back from
  `claude-opus-5.5` to `gpt-4.1`; switch with `gh auth switch --user <account>` for Claude models.
- Override the model with `GITHUB_COPILOT_MODEL`.

## Authentication (no PATs)

- GitHub: `gh auth login` (OAuth).
- Azure DevOps: Entra ID through Git Credential Manager for Git, and `Get-AzdoToken` for REST calls. Sign in
  once with `$env:AZURE_CONFIG_DIR = "$HOME\.azure-azdo"; az login`.
- The profile warns if `AZDO_PERSONAL_ACCESS_TOKEN` or `AZURE_DEVOPS_EXT_PAT` is set.

## Troubleshooting

- Execution policy error: `Set-ExecutionPolicy RemoteSigned -Scope CurrentUser`.
- Profile not loading: check `$env:LOCAL_CONFIGS_PATH` and `Test-Path $PROFILE`.
