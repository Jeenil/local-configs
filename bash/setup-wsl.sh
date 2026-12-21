#!/bin/bash

set -euo pipefail # Exit on errors and undefined variables.

if [[ ! -s "/etc/os-release" ]]; then
  echo "Error: This script is intended to be run inside Ubuntu WSL (Windows Subsystem for Linux)." >&2
  exit
fi

# shellcheck source=/dev/null
source /etc/os-release

if [[ "${ID:-}" != "ubuntu" ]]; then
  echo "Error: This script is intended to be run inside Ubuntu WSL (Windows Subsystem for Linux)." >&2
  exit
fi

# -----------
# Constants
# -----------

FULL_NAME="Jeenil Patel"
GITHUB_USERNAME="Jeenil"
GITHUB_EMAIL="32281134+Jeenil@users.noreply.github.com"
CONFIGS_BRANCH="feature/jeenil/gh-token-and-model"
CONFIGS_UPSTREAM_URL="https://github.com/Zamiell/configs.git"
AZDO_ORG="logixhealth"
AZDO_RESOURCE_ID="499b84ac-1321-427f-aa17-267ca6975798"

# The Windows home directory is where the SSH keys are copied from.
WINDOWS_HOME=$(cd /mnt/c && wslpath -u "$(cmd.exe /C 'echo %USERPROFILE%' 2> /dev/null | tr -d '\r')" 2> /dev/null || true)

# -----------
# Subroutines
# -----------

clone-personal-repo() {
  if [[ -z "${1:-}" ]]; then
    echo "You must pass the repository name as the first argument." >&2
    return 1
  fi
  local repository_name="$1"

  local repository_path="$REPOSITORIES_DIR/$repository_name"
  if [[ ! -d "$repository_path" ]]; then
    git clone "https://github.com/$GITHUB_USERNAME/$repository_name.git" "$repository_path"
    git -C "$repository_path" config user.name "$FULL_NAME"
    git -C "$repository_path" config user.email "$GITHUB_EMAIL"
  fi
}

# The owner is whoever has the personal SSH key, either already in WSL or on the Windows side.
is-owner() {
  [[ -s "$HOME/.ssh/id_ed25519" ]] || [[ -f "$WINDOWS_HOME/.ssh/id_ed25519" ]]
}

get-github-latest-release-url() {
  local repository="$1"
  if [[ -z "$repository" ]]; then
    echo "You must pass this function the GitHub author and repository name as the first argument." >&2
    exit 1
  fi

  local filename_template="$2"
  if [[ -z "$filename_template" ]]; then
    echo "You must pass this function the filename template as the second argument." >&2
    exit 1
  fi

  local latest_release_json
  latest_release_json=$(curl --silent --fail --show-error --location "https://api.github.com/repos/${repository}/releases/latest")

  local tag_name
  tag_name=$(jq --raw-output '.tag_name' <<< "$latest_release_json")

  # Check if TAG_NAME is empty or literal "null" (which jq returns if the key is missing).
  if [[ -z "$tag_name" ]] || [[ "$tag_name" == "null" ]]; then
    echo "Failed to fetch the latest version of: $repository" >&2
    exit 1
  fi

  local version
  version="${tag_name#v}"

  local filename
  filename="${filename_template//\{tag_name\}/$tag_name}"
  filename="${filename//\{version\}/$version}"
  echo "https://github.com/${repository}/releases/download/${tag_name}/${filename}"
}

# Clones every enabled repository in the work Azure DevOps organization over HTTPS. Uses an Entra ID
# token from the dedicated "~/.azure-azdo" Azure CLI profile to list them (no PATs); Git Credential
# Manager handles the clone sign-in.
clone-azdo-repos() {
  local az_path="/usr/bin/az"
  if [[ ! -x "$az_path" ]]; then
    echo "Warning: Linux Azure CLI not found at $az_path - skipping Azure DevOps clones." >&2
    return 0
  fi

  export AZURE_CONFIG_DIR="$HOME/.azure-azdo"
  local token repositories
  if ! "$az_path" account show --output none 2> /dev/null \
    && ! "$az_path" login --allow-no-subscriptions --only-show-errors --output none; then
    unset AZURE_CONFIG_DIR
    echo "Warning: Azure DevOps sign-in failed - skipping Azure DevOps clones." >&2
    return 0
  fi
  if ! token=$("$az_path" account get-access-token --resource "$AZDO_RESOURCE_ID" --query accessToken --output tsv) \
    || ! repositories=$(curl --silent --fail --show-error \
      --header "Authorization: Bearer $token" \
      "https://dev.azure.com/$AZDO_ORG/_apis/git/repositories?api-version=7.1" \
      | jq --raw-output '.value[] | select(.isDisabled | not) | [.project.name, .name] | @tsv'); then
    unset AZURE_CONFIG_DIR
    echo "Warning: could not list Azure DevOps repositories - skipping Azure DevOps clones." >&2
    return 0
  fi
  unset AZURE_CONFIG_DIR

  local project name repository_path
  while IFS=$'\t' read -r project name; do
    if [[ -z "$name" ]] || [[ -d "$REPOSITORIES_DIR/$name" ]]; then
      continue
    fi
    repository_path="$REPOSITORIES_DIR/$name"
    if git clone "https://dev.azure.com/$AZDO_ORG/${project// /%20}/_git/$name" "$repository_path"; then
      git -C "$repository_path" config user.name "$FULL_NAME"
      git -C "$repository_path" config user.email "${WORK_EMAIL:-$GITHUB_EMAIL}"
    else
      echo "Warning: failed to clone $project/$name." >&2
    fi
  done <<< "$repositories"
}

install-binary-from-tar-url() {
  local download_url="$1"
  if [[ -z "$download_url" ]]; then
    echo "You must pass this function the tar download URL as the first argument." >&2
    exit 1
  fi

  local binary_name="$2"
  if [[ -z "$binary_name" ]]; then
    echo "You must pass this function the binary name as the second argument." >&2
    exit 1
  fi

  local filename
  filename="${download_url##*/}"

  local tmp_path
  tmp_path="/tmp/$filename"

  curl --silent --fail --show-error --location --output "$tmp_path" "$download_url"
  tar -xzf "$tmp_path" -C /tmp
  sudo mv "/tmp/$binary_name" /usr/local/bin/
  rm "$tmp_path"
}

# ----------
# Main setup
# ----------

# Update.
sudo apt-get update
sudo apt-get upgrade --yes
sudo apt-get install --yes \
  age \
  bind9-dnsutils \
  build-essential \
  gh \
  git \
  jq \
  libffi-dev \
  libssl-dev \
  libyaml-dev \
  pkg-config \
  podman \
  python-is-python3 \
  ripgrep \
  ruby-dev \
  shellcheck \
  unzip \
  zlib1g-dev

# Authenticate to GitHub before cloning private repositories.
if ! gh auth status --hostname github.com > /dev/null 2>&1; then
  gh auth login --hostname github.com --git-protocol https --web
fi
gh auth setup-git

# Set up SSH.
SSH_DIR="$HOME/.ssh"
mkdir -p "$SSH_DIR"
if is-owner; then
  if [[ ! -s "$SSH_DIR/id_ed25519" ]] && [[ -f "$WINDOWS_HOME/.ssh/id_ed25519" ]]; then
    cp "$WINDOWS_HOME/.ssh/id_ed25519" "$SSH_DIR/id_ed25519"
    chmod 600 "$SSH_DIR/id_ed25519"
  fi
  if [[ ! -s "$SSH_DIR/id_ed25519.pub" ]] && [[ -f "$WINDOWS_HOME/.ssh/id_ed25519.pub" ]]; then
    cp "$WINDOWS_HOME/.ssh/id_ed25519.pub" "$SSH_DIR/id_ed25519.pub"
  fi
fi

# Clone personal repositories.
# Use HTTPS for configs so it works on fresh machines without SSH keys set up yet.
REPOSITORIES_DIR="$HOME/repositories"
mkdir -p "$REPOSITORIES_DIR"
cd "$REPOSITORIES_DIR"
if [[ ! -d "$REPOSITORIES_DIR/configs" ]]; then
  git clone --branch "$CONFIGS_BRANCH" "https://github.com/$GITHUB_USERNAME/configs.git"
  git -C "$REPOSITORIES_DIR/configs" remote add upstream "$CONFIGS_UPSTREAM_URL"
fi
git -C "$REPOSITORIES_DIR/configs" config user.name "$FULL_NAME"
git -C "$REPOSITORIES_DIR/configs" config user.email "$GITHUB_EMAIL"

if [[ ! -d "$REPOSITORIES_DIR/local-configs" ]]; then
  git clone "https://github.com/$GITHUB_USERNAME/local-configs.git" "$REPOSITORIES_DIR/local-configs"
fi
git -C "$REPOSITORIES_DIR/local-configs" config user.name "$FULL_NAME"
git -C "$REPOSITORIES_DIR/local-configs" config user.email "$GITHUB_EMAIL"

if [[ ! -d "$REPOSITORIES_DIR/secrets" ]]; then
  git clone "https://github.com/$GITHUB_USERNAME/secrets.git" "$REPOSITORIES_DIR/secrets"
fi
git -C "$REPOSITORIES_DIR/secrets" config user.name "$FULL_NAME"
git -C "$REPOSITORIES_DIR/secrets" config user.email "$GITHUB_EMAIL"

if is-owner; then
  if ! ssh-keygen -F github.com &> /dev/null; then
    ssh-keyscan github.com >> "$HOME/.ssh/known_hosts" 2> /dev/null
  fi

  # Clone personal GitHub project repositories (notes, reference info, and Terraform modules).
  clone-personal-repo "notes"
  clone-personal-repo "info"
  clone-personal-repo "terraform-azuread-identity-governance"
  clone-personal-repo "terraform-provider-azuread"
  clone-personal-repo "entra-vacuum"
  # Note: "terraform-azuread-identity-governance2" is just a second worktree of the
  # "terraform-azuread-identity-governance" repo checked out on a different branch for parallel
  # work. If you need it on a fresh machine, recreate it manually:
  #   git -C "$REPOSITORIES_DIR/terraform-azuread-identity-governance" worktree add \
  #     "$REPOSITORIES_DIR/terraform-azuread-identity-governance2" <branch-name>
fi

# Load Git settings.
"$REPOSITORIES_DIR/configs/bash/other/set-git-settings.sh"

# Use the Windows Git Credential Manager so Azure DevOps signs in with Entra ID (no PATs).
# Git for Windows moved GCM from mingw64 to ucrt64; the old path still works but warns.
for gcm_dir in ucrt64 mingw64; do
  GCM_PATH="/mnt/c/Program Files/Git/$gcm_dir/bin/git-credential-manager.exe"
  if [[ -x "$GCM_PATH" ]]; then
    git config --global credential.helper "${GCM_PATH// /\\ }"
    git config --global credential.https://dev.azure.com.useHttpPath true
    git config --global credential.azreposCredentialType oauth
    break
  fi
done

if is-owner; then
  git config --global user.name "$FULL_NAME"
  git config --global user.email "$GITHUB_EMAIL"
fi

# Run the work-specific setup, which lives in the private "secrets" repository.
WORK_SETUP_PATH="$REPOSITORIES_DIR/secrets/work/setup-work.sh"
if [[ -s "$WORK_SETUP_PATH" ]]; then
  # shellcheck source=/dev/null
  source "$WORK_SETUP_PATH"
  work-setup-early
fi

# Decrypt secrets.
if is-owner; then
  # Decrypt env vars (API keys, tokens, etc.) from the encrypted secrets repo.
  if age --decrypt --identity "$SSH_DIR/id_ed25519" --output "$HOME/.env" "$REPOSITORIES_DIR/secrets/.env.age" 2> /dev/null; then
    chmod 600 "$HOME/.env"
  else
    echo "Warning: could not decrypt secrets - SSH key on this machine may not be a recipient. Skipping." >&2
  fi
else
  echo "Warning: no SSH identity key found in WSL or Windows; secrets were cloned but age-encrypted files cannot be decrypted." >&2
fi

# Load the Bash configs.
BASHRC_PATH="$HOME/.bashrc"

# Patch existing .bashrc files: insert fnm init before the configs source if missing.
if grep --quiet 'CONFIGS_REPO_PATH=' "$BASHRC_PATH" && ! grep --quiet 'local/share/fnm' "$BASHRC_PATH"; then
  # shellcheck disable=SC2016
  sed --in-place 's|^CONFIGS_REPO_PATH=|# Initialize fnm (Node.js version manager) before loading configs that run npm.\nFNM_PATH="$HOME/.local/share/fnm"\nif [[ -d "$FNM_PATH" ]]; then\n  export PATH="$FNM_PATH:$PATH"\n  eval "$(fnm env --shell bash)"\nfi\n\nCONFIGS_REPO_PATH=|' "$BASHRC_PATH"
fi

if ! grep --quiet "Load the commands from the \"configs\"" "$BASHRC_PATH"; then
  # shellcheck disable=SC2016
  echo '
# Initialize fnm (Node.js version manager) before loading configs that run npm.
FNM_PATH="$HOME/.local/share/fnm"
if [[ -d "$FNM_PATH" ]]; then
  export PATH="$FNM_PATH:$PATH"
  eval "$(fnm env --shell bash)"
fi

# Load the commands from the "configs" GitHub repository: https://github.com/Jeenil/configs
CONFIGS_REPO_PATH="$HOME/repositories/configs"
# shellcheck source=/dev/null
source "$CONFIGS_REPO_PATH/bash/bashrc.sh"

# Load personal overrides and additions.
# shellcheck source=/dev/null
if [[ -s "$HOME/.bashrc_local.sh" ]]; then
  source "$HOME/.bashrc_local.sh"
fi
' >> "$BASHRC_PATH"
fi

# Install personal Bash overrides.
if is-owner; then
  cp "$REPOSITORIES_DIR/local-configs/bash/.bash_profile" "$HOME/.bash_profile"
  cp "$REPOSITORIES_DIR/local-configs/bash/bashrc_local.sh" "$HOME/.bashrc_local.sh"

  # Link the personal Copilot instructions so they apply in every repository.
  mkdir -p "$HOME/.copilot"
  ln --symbolic --force --no-target-directory \
    "$REPOSITORIES_DIR/local-configs/copilot/copilot-instructions.md" \
    "$HOME/.copilot/copilot-instructions.md"
fi

# -----------------------------
# Install programming languages
# -----------------------------

# Install fnm.
# https://github.com/Schniz/fnm
if ! command -v fnm &> /dev/null; then
  # The "--skip-shell" is necessary to prevent fnm from modifying the ".bashrc" file.
  curl --silent --fail --show-error --location https://fnm.vercel.app/install | bash -s -- --skip-shell

  # Add it to PATH for the current session.
  FNM_PATH="$HOME/.local/share/fnm"
  export PATH="$FNM_PATH:$PATH"
  eval "$(fnm env --shell bash)"
fi

# Install Node.js via fnm. Don't guard with "command -v node" — Windows node bleeds into WSL
# PATH via interop and would cause this to be skipped, leaving fnm with no version installed.
if command -v fnm &> /dev/null; then
  fnm install --lts
fi

# Install Bun.
# https://bun.sh/
if ! command -v bun &> /dev/null; then
  curl --silent --fail --show-error --location https://bun.sh/install | bash
fi

# Add bun to PATH for the current session (the installer only modifies .bashrc).
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"

# Install Bundler (for Jekyll docs previews). Installed system-wide so it lands in
# /usr/local/bin, which is already on PATH. The version matches "BUNDLED WITH" in
# helpful-cmdts/docs/Gemfile.lock; the Ubuntu apt package is older.
if ! command -v bundle &> /dev/null; then
  sudo gem install bundler --version 4.1.0
fi

# Install uv.
# https://docs.astral.sh/uv/getting-started/installation/
if ! command -v uv &> /dev/null; then
  curl --silent --fail --show-error --location https://astral.sh/uv/install.sh | sh
fi

# Install PowerShell.
# https://learn.microsoft.com/en-us/powershell/scripting/install/install-ubuntu
if ! command -v pwsh &> /dev/null; then
  DEB_PATH="/tmp/packages-microsoft-prod.deb"
  # Microsoft's package repo lags Ubuntu releases; use the latest supported LTS version.
  PWSH_UBUNTU_VERSION="24.04"
  curl --silent --fail --show-error --location --output "$DEB_PATH" "https://packages.microsoft.com/config/ubuntu/$PWSH_UBUNTU_VERSION/packages-microsoft-prod.deb"
  sudo dpkg --install "$DEB_PATH"
  rm "$DEB_PATH"
  sudo apt-get update
  sudo apt-get install powershell --yes
fi

# Install Terraform.
# https://developer.hashicorp.com/terraform/tutorials/aws-get-started/install-cli
if ! command -v terraform &> /dev/null; then
  curl --silent --fail --show-error --location https://apt.releases.hashicorp.com/gpg \
    | gpg --dearmor \
    | sudo tee /usr/share/keyrings/hashicorp-archive-keyring.gpg > /dev/null
  # HashiCorp's repo lags Ubuntu releases; use the latest supported LTS codename.
  echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com noble main" \
    | sudo tee /etc/apt/sources.list.d/hashicorp.list
  sudo apt-get update
  sudo apt-get install terraform --yes
fi

# Install `terraform-docs`.
# https://github.com/terraform-docs/terraform-docs
if ! command -v terraform-docs &> /dev/null; then
  DOWNLOAD_URL=$(get-github-latest-release-url "terraform-docs/terraform-docs" "terraform-docs-v{version}-linux-amd64.tar.gz")
  install-binary-from-tar-url "$DOWNLOAD_URL" "terraform-docs"
fi

# Install Pulumi.
if ! command -v pulumi &> /dev/null; then
  curl --silent --fail --show-error --location https://get.pulumi.com | sh
  export PATH="$PATH:$HOME/.pulumi/bin"
fi

# Install Helm.
# https://helm.sh/docs/intro/install/
if ! command -v helm &> /dev/null; then
  curl --silent --fail --show-error --location https://packages.buildkite.com/helm-linux/helm-debian/gpgkey | gpg --dearmor | sudo tee /usr/share/keyrings/helm.gpg > /dev/null
  echo "deb [signed-by=/usr/share/keyrings/helm.gpg] https://packages.buildkite.com/helm-linux/helm-debian/any/ any main" | sudo tee /etc/apt/sources.list.d/helm-stable-debian.list
  sudo apt-get update
  sudo apt-get install helm --yes
fi

# Install helmfmt.
# https://github.com/digitalstudium/helmfmt
if ! command -v helmfmt &> /dev/null; then
  curl --silent --fail --show-error --location https://github.com/digitalstudium/helmfmt/releases/latest/download/helmfmt_Linux_x86_64.tar.gz | sudo tar -xzf - -C /usr/local/bin/ helmfmt
fi

# --------------------------------
# Install quality of life software
# --------------------------------

# Install zoxide.
# https://github.com/ajeetdsouza/zoxide
if ! command -v zoxide &> /dev/null; then
  curl --silent --fail --show-error --location https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh | sh
fi

# Install fzf.
# https://github.com/junegunn/fzf
if ! command -v fzf &> /dev/null; then
  DOWNLOAD_URL=$(get-github-latest-release-url "junegunn/fzf" "fzf-{version}-linux_amd64.tar.gz")
  install-binary-from-tar-url "$DOWNLOAD_URL" "fzf"
fi

# -------------
# Install tools
# -------------

# Install the GitHub CLI.
# https://github.com/cli/cli/blob/trunk/docs/install_linux.md#debian
if ! command -v gh &> /dev/null; then
  sudo mkdir -p -m 755 /etc/apt/keyrings
  curl --silent --fail --show-error --location https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg > /dev/null
  sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
  sudo mkdir -p -m 755 /etc/apt/sources.list.d
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
  sudo apt update
  sudo apt install gh -y
fi

# Set up browser integration for WSL.
# Creates a wrapper that forwards URLs to the Windows default browser, which lets tools like az login
# open a browser instead of falling back to device code. Use rundll32 rather than "cmd.exe /C start":
# cmd treats "&" in OAuth URLs as a command separator, which drops parameters such as "scope".
# shellcheck disable=SC2016
WSLOPEN_CONTENT='#!/bin/bash
exec /mnt/c/Windows/System32/rundll32.exe url.dll,FileProtocolHandler "$1"'
if [[ "$(cat /usr/local/bin/wslopen 2> /dev/null)" != "$WSLOPEN_CONTENT" ]]; then
  echo "$WSLOPEN_CONTENT" | sudo tee /usr/local/bin/wslopen > /dev/null
  sudo chmod +x /usr/local/bin/wslopen
fi
export BROWSER=wslopen
if ! grep --quiet 'BROWSER=wslopen' "$BASHRC_PATH"; then
  echo 'export BROWSER=wslopen' >> "$BASHRC_PATH"
fi

# Install the Azure CLI.
# https://learn.microsoft.com/en-us/cli/azure/install-azure-cli-linux?view=azure-cli-latest&pivots=apt#option-1-install-with-one-command
# The Windows "az" leaks into PATH through WSL interop, so check for the Linux binary directly.
if [[ ! -x /usr/bin/az ]]; then
  curl --silent --fail --show-error --location https://aka.ms/InstallAzureCLIDeb | sudo bash
else
  /usr/bin/az upgrade --yes
fi

if [[ -s "$WORK_SETUP_PATH" ]]; then
  work-setup-late
  clone-azdo-repos
fi

echo -e "\nSuccessfully set up WSL."
