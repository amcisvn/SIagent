#!/usr/bin/env bash
# ==============================================================================
# SIagent — Universal Linux Entrypoint for Apostate Linux Cloud Edition
# Cloned from https://github.com/amcisvn/SIagent
# Supports: --update | --verify | --status | --stop | --foreground | --no-watchdog
# ==============================================================================
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec bash "${SCRIPT_DIR}/bootstrap-linux.sh" "$@"
