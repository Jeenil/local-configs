#!/bin/bash

set -euo pipefail # Exit on errors and undefined variables.

# Get the directory of this script:
# https://stackoverflow.com/questions/59895/getting-the-source-directory-of-a-bash-script-from-within
DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &> /dev/null && pwd)

REPO=$(basename "$DIR")

cd "$DIR"

bunx prettier --log-level=warn --check .
find . \( -name "node_modules" -o -name ".git" \) -prune -o -type f -name "*.sh" -exec shellcheck --source-path=SCRIPTDIR {} +

echo "Successfully linted $REPO."
