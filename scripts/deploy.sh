#!/usr/bin/env bash
# ==============================================================================
# SIagent — Universal Linux Entrypoint for Apostate Linux Cloud Edition
# Cloned from https://github.com/amcisvn/SIagent
# Auto-elevates to root (uid=0) via `sudo -n -E` when not already root/container-root.
# Supports: --ensure | --update | --verify | --status | --stop | --foreground | --no-watchdog | --install-cron
# ==============================================================================
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ "$(id -u)" -ne 0 ] && [ "${APOSTATE_NO_SUDO:-0}" != "1" ]; then
  if command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
    echo "[siagent] Elevating to root via sudo -n -E ..."
    exec sudo -E bash "${SCRIPT_DIR}/bootstrap-linux.sh" "$@"
  fi
fi

exec bash "${SCRIPT_DIR}/bootstrap-linux.sh" "$@"
