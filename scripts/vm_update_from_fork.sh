#!/usr/bin/env bash
set -euo pipefail

# Usage:
#   ./scripts/vm_update_from_fork.sh <fork_repo_url> [branch]
# Example:
#   ./scripts/vm_update_from_fork.sh https://github.com/JaideepCherukuri/litellm.git main

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <fork_repo_url> [branch]" >&2
  exit 1
fi

FORK_REPO_URL="$1"
BRANCH="${2:-main}"

WORKDIR="/opt/litellm-src"
SERVICE_NAME="litellm"
CONFIG_FILE="/etc/litellm/config.yaml"
PYTHON_BIN="python3"
LITELLM_MASTER_KEY="${LITELLM_MASTER_KEY:-}"

if ! command -v git >/dev/null 2>&1; then
  echo "git is required" >&2
  exit 1
fi

if ! command -v "$PYTHON_BIN" >/dev/null 2>&1; then
  echo "python3 is required" >&2
  exit 1
fi

if [[ ! -f "$CONFIG_FILE" ]]; then
  echo "Missing config file: $CONFIG_FILE" >&2
  exit 1
fi

sudo mkdir -p "$WORKDIR"
sudo chown -R "$USER":"$USER" "$WORKDIR"

if [[ ! -d "$WORKDIR/.git" ]]; then
  git clone "$FORK_REPO_URL" "$WORKDIR"
fi

git -C "$WORKDIR" remote set-url origin "$FORK_REPO_URL"
git -C "$WORKDIR" fetch origin "$BRANCH"
git -C "$WORKDIR" checkout "$BRANCH"
git -C "$WORKDIR" reset --hard "origin/$BRANCH"

"$PYTHON_BIN" -m pip install --upgrade pip
"$PYTHON_BIN" -m pip install -e "$WORKDIR[proxy]"

sudo systemctl restart "$SERVICE_NAME"
sleep 3
sudo systemctl --no-pager --full status "$SERVICE_NAME" || true

echo
echo "Smoke test:"
if [[ -n "$LITELLM_MASTER_KEY" ]]; then
  curl -sS http://127.0.0.1:8080/v1/models -H "Authorization: Bearer $LITELLM_MASTER_KEY" | head -c 500
else
  echo "Set LITELLM_MASTER_KEY to run authenticated /v1/models smoke test"
fi
echo
