# Personal rules for every repository

These rules apply in every repo. Repo rules in `AGENTS.md` add to them.

## Safety and compliance

- LogixHealth handles PHI under HIPAA. Never read, query, copy, or output
  patient data (PHI or PII). Treat data exports as PHI unless confirmed
  synthetic or de-identified.
- Never change live infrastructure directly (`terraform apply`,
  `terragrunt apply`, `pulumi up`, `kubectl apply`, `helm upgrade`, or
  `ansible-playbook` against real hosts). Changes reach real environments only
  through pipelines and Flux. Read-only commands such as `terraform plan` are
  fine.
- Personal access tokens (PATs) for Azure DevOps are forbidden. Ignore
  `AZDO_PERSONAL_ACCESS_TOKEN` and `AZURE_DEVOPS_EXT_PAT`, never print or write
  tokens, and never change Git remote URLs to bypass auth. For Azure DevOps REST
  calls, use an Entra ID Bearer token from
  `AZURE_CONFIG_DIR="$HOME/.azure-azdo"`
  (`az account get-access-token --resource 499b84ac-1321-427f-aa17-267ca6975798 --query accessToken --output tsv`),
  signed in as the human's normal account (never an admin or service account).
- Use `aks-shell.sh` for AKS and `kubectl` access. Never activate a PIM role
  without explicit user authorization for that specific role and scope.
- Open PRs only as the human's normal account.
