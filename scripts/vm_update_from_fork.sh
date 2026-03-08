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
HEALTH_URL="${HEALTH_URL:-http://127.0.0.1:8080/v1/models}"
HEALTH_TIMEOUT_SECONDS="${HEALTH_TIMEOUT_SECONDS:-60}"
PIP_FLAGS="--user --break-system-packages"

service_user() {
  local user
  user="$(systemctl show -p User --value "$SERVICE_NAME" 2>/dev/null || true)"
  if [[ -z "$user" ]]; then
    user="openclaw"
  fi
  printf '%s\n' "$user"
}

SERVICE_USER="$(service_user)"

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
sudo chown -R "$SERVICE_USER":"$SERVICE_USER" "$WORKDIR"

if [[ ! -d "$WORKDIR/.git" ]]; then
  sudo -u "$SERVICE_USER" -H git clone "$FORK_REPO_URL" "$WORKDIR"
fi

sudo -u "$SERVICE_USER" -H git -C "$WORKDIR" remote set-url origin "$FORK_REPO_URL"
sudo -u "$SERVICE_USER" -H git -C "$WORKDIR" fetch origin "$BRANCH"
sudo -u "$SERVICE_USER" -H bash -lc "git -C '$WORKDIR' checkout '$BRANCH' || git -C '$WORKDIR' checkout -b '$BRANCH' --track 'origin/$BRANCH'"
sudo -u "$SERVICE_USER" -H git -C "$WORKDIR" reset --hard "origin/$BRANCH"

sudo -u "$SERVICE_USER" -H bash -lc "$PYTHON_BIN -m pip install $PIP_FLAGS --upgrade pip"
sudo -u "$SERVICE_USER" -H bash -lc "$PYTHON_BIN -m pip install $PIP_FLAGS -e '$WORKDIR[proxy]'"

sudo systemctl restart "$SERVICE_NAME"

echo "Waiting for service health..."
started_at="$(date +%s)"
status_code="000"

while true; do
  if [[ -n "$LITELLM_MASTER_KEY" ]]; then
    status_code="$(curl -sS -o /dev/null -w '%{http_code}' "$HEALTH_URL" -H "Authorization: Bearer $LITELLM_MASTER_KEY" || true)"
  else
    status_code="$(curl -sS -o /dev/null -w '%{http_code}' "$HEALTH_URL" || true)"
  fi

  if [[ "$status_code" == "200" ]]; then
    break
  fi

  now="$(date +%s)"
  elapsed="$((now - started_at))"
  if (( elapsed >= HEALTH_TIMEOUT_SECONDS )); then
    echo "Health check failed after ${HEALTH_TIMEOUT_SECONDS}s (last status: $status_code)" >&2
    sudo systemctl --no-pager --full status "$SERVICE_NAME" || true
    sudo journalctl -u "$SERVICE_NAME" -n 80 --no-pager || true
    exit 1
  fi

  sleep 2
done

echo "Service is healthy (HTTP $status_code)."
sudo systemctl --no-pager --full status "$SERVICE_NAME" | sed -n '1,20p' || true

if [[ -n "$LITELLM_MASTER_KEY" ]]; then
  echo
  echo "Smoke test output:"
  curl -sS "$HEALTH_URL" -H "Authorization: Bearer $LITELLM_MASTER_KEY" | head -c 500
  echo
else
  echo "Tip: set LITELLM_MASTER_KEY to run authenticated smoke output check."
fi
