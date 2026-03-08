#!/usr/bin/env bash
set -euo pipefail

# Keep your fork in sync with BerriAI/litellm.
# Run from anywhere on your local machine.

REPO_DIR="${REPO_DIR:-$PWD}"
BRANCH="${1:-main}"

if [[ ! -d "$REPO_DIR/.git" ]]; then
  echo "Not a git repo: $REPO_DIR" >&2
  exit 1
fi

git -C "$REPO_DIR" fetch upstream "$BRANCH"
git -C "$REPO_DIR" checkout "$BRANCH"
git -C "$REPO_DIR" rebase "upstream/$BRANCH"
git -C "$REPO_DIR" push origin "$BRANCH"

echo "Fork synced: origin/$BRANCH now includes upstream/$BRANCH"
