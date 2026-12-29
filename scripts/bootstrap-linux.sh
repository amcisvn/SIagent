#!/usr/bin/env bash
# ==============================================================================
# Apostate Linux Cloud Edition (All-in-One Universal Installer + Self-Healing Watchdog)
# ==============================================================================
# Works out-of-the-box on BOTH:
#   - Fresh / bare Linux x86_64 hosts (no Chrome, no Xvfb, no zstd, no Node, no Python, no root)
#   - Legacy Muse AI / Codex / CloudRun / Colab / Kaggle hosts (auto-closes overlapping
#     Chrome, Opera, Xvfb, x11vnc, websockify, xfce4, aaio_socks5_daemon.cjs,
#     codex_socks_tunnel.py, http_worker.py, muse_agent.py, desktop_bridge.py)
#
# Multi-mirror download (auto-fallback when huggingface.co is blocked, e.g. Codex):
#   1) https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate
#   2) https://lab.mc.is/assets
#   3) https://mc.is/assets
#   Force lab.mc.is directly: APOSTATE_MIRROR=lab
#
# Disk-safe staging (handles small /tmp tmpfs 512M on Muse VMs):
#   Stages downloads & extraction beside INSTALL_DIR on the persistent disk (atomic mv),
#   only using TMPDIR when writable and >= 1 GiB free.
#
# VM-replace & force-update resilient runtime dir:
#   Stores watchdog runner, PID, log, verify frame, and self-copy under
#   $(dirname "$INSTALL_DIR")/.apostate-runtime/ (sibling of INSTALL_DIR, NOT /tmp),
#   so it survives both VM replace and `--update` (which replaces INSTALL_DIR).
#   Supports `--ensure` for 1-line Muse runtime hooks / cron self-revival after VM replace.
#
# Subcommands:
#   --ensure | --update | --status | --verify | --stop | --foreground | --install-cron
# ==============================================================================
set -euo pipefail

DEFAULT_HF_BASE="https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate"
DEFAULT_LAB_BASE="https://lab.mc.is/assets"
DEFAULT_MC_BASE="https://mc.is/assets"
MIRROR_PREF="${APOSTATE_MIRROR:-auto}"
BUNDLE_URL="${APOSTATE_BUNDLE_URL:-}"
INSTALL_DIR="${APOSTATE_INSTALL_DIR:-}"
FORCE_UPDATE="${APOSTATE_FORCE_UPDATE:-0}"
WATCHDOG="${APOSTATE_WATCHDOG:-1}"
FOREGROUND="${APOSTATE_FOREGROUND:-0}"
INSTALL_CRON="${APOSTATE_INSTALL_CRON:-0}"
WAIT_READY_SEC="${APOSTATE_WAIT_READY_SEC:-25}"
REQUIRE_ROOT="${APOSTATE_REQUIRE_ROOT:-0}"
NO_SUDO="${APOSTATE_NO_SUDO:-0}"
ACTION="run"

# --- Auto-elevate to root (UID 0 / container root) when passwordless sudo is available ---
if [ "$(id -u)" -ne 0 ] && [ "$NO_SUDO" != "1" ]; then
  if command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
    if [ -f "${BASH_SOURCE[0]:-}" ] && [ -r "${BASH_SOURCE[0]:-}" ]; then
      echo "[apostate-bootstrap] Elevating to root (uid=0) via sudo -n -E ..."
      exec sudo -E bash "${BASH_SOURCE[0]}" "$@"
    fi
  elif [ "$REQUIRE_ROOT" = "1" ]; then
    echo "[apostate-bootstrap] ERROR: root privileges (uid=0 or container root) required. Re-run with sudo -E." >&2
    exit 1
  else
    echo "[apostate-bootstrap] WARN: running as non-root uid=$(id -u); recommend running as root / container root (sudo -E) for full legacy reclaim & tailscaled socket access." >&2
  fi
fi

for arg in "$@"; do
  case "$arg" in
    --ensure|-e) ACTION="ensure" ;;
    --update|-u) FORCE_UPDATE="1" ;;
    --foreground|-f) FOREGROUND="1" ;;
    --no-watchdog) WATCHDOG="0" ;;
    --install-cron) INSTALL_CRON="1" ;;
    --status|--verify) ACTION="verify" ;;
    --stop) ACTION="stop" ;;
    --help|-h)
      echo "Usage: bootstrap-linux-cloud.sh [--ensure] [--update] [--foreground] [--no-watchdog] [--install-cron] [--status|--verify] [--stop]"
      exit 0
      ;;
  esac
done

# --- Helper: HTTP download with curl -> wget -> python3 fallback ---
http_get_file() {
  local url="$1" out="$2"
  rm -f "$out" 2>/dev/null || true
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --retry 2 --connect-timeout 8 --max-time 240 "$url" -o "$out"
  elif command -v wget >/dev/null 2>&1; then
    wget -q --timeout=12 --tries=2 -O "$out" "$url"
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c "import urllib.request,sys; req=urllib.request.Request(sys.argv[1], headers={'User-Agent':'Mozilla/5.0'}); open(sys.argv[2],'wb').write(urllib.request.urlopen(req, timeout=240).read())" "$url" "$out"
  else
    echo "[apostate-bootstrap] ERROR: neither curl, wget, nor python3 found to download $url" >&2
    return 1
  fi
}

http_get_str() {
  local url="$1"
  if command -v curl >/dev/null 2>&1; then
    curl -fsS --max-time 4 "$url" 2>/dev/null || return 1
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- --timeout=4 "$url" 2>/dev/null || return 1
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c "import urllib.request,sys; print(urllib.request.urlopen(sys.argv[1], timeout=4).read().decode('utf-8','ignore'))" "$url" 2>/dev/null || return 1
  else
    return 1
  fi
}

detect_live_port() {
  local p
  for p in "${PORT:-}" 18990 8080; do
    [ -n "$p" ] || continue
    if http_get_str "http://127.0.0.1:${p}/api/health" | grep -q '"apostate-linux-agent"'; then
      echo "$p"
      return 0
    fi
  done
  return 1
}

# --- Auto-select persistent install directory across Codex, Muse, Kaggle, Colab, CloudRun, VPS ---
if [ -z "$INSTALL_DIR" ]; then
  if [ -d "/home/hatch/workspace" ] && [ -w "/home/hatch/workspace" ]; then
    INSTALL_DIR="/home/hatch/workspace/apostate-linux-agent-x64"
  elif [ -d "/workspace" ] && [ -w "/workspace" ]; then
    INSTALL_DIR="/workspace/apostate-linux-agent-x64"
  elif [ -d "/kaggle/working" ] && [ -w "/kaggle/working" ]; then
    INSTALL_DIR="/kaggle/working/apostate-linux-agent-x64"
  elif [ -d "/content" ] && [ -w "/content" ]; then
    INSTALL_DIR="/content/apostate-linux-agent-x64"
  elif [ -n "${HOME:-}" ] && [ -w "${HOME:-}" ]; then
    INSTALL_DIR="${HOME}/apostate-linux-agent-x64"
  else
    INSTALL_DIR="/tmp/apostate-linux-agent-x64"
  fi
fi

# --- Persistent sibling runtime dir (survives /tmp wipes, VM replace, AND --update) ---
RUNTIME_DIR="${APOSTATE_RUNTIME_DIR:-$(dirname "$INSTALL_DIR")/.apostate-runtime}"
mkdir -p "$RUNTIME_DIR" 2>/dev/null || true
LOG_FILE="${APOSTATE_LOG_FILE:-${RUNTIME_DIR}/apostate-agent.log}"
WD_PID_FILE="${RUNTIME_DIR}/watchdog.pid"
WATCHDOG_SCRIPT="${RUNTIME_DIR}/watchdog-runner.sh"
PERSIST_BOOTSTRAP="${RUNTIME_DIR}/bootstrap-linux.sh"

stop_all() {
  for pf in "$WD_PID_FILE" "/tmp/apostate-watchdog.pid"; do
    if [ -f "$pf" ]; then
      local old_wd
      old_wd="$(cat "$pf" 2>/dev/null || true)"
      if [ -n "$old_wd" ] && [ "$old_wd" != "$$" ]; then
        kill "$old_wd" 2>/dev/null || true
      fi
      rm -f "$pf" 2>/dev/null || true
    fi
  done
  pkill -x apostate 2>/dev/null || true
  pkill -x apostate-browse 2>/dev/null || true
  echo "[apostate-bootstrap] Stopped watchdog, apostate, and apostate-browser."
}

verify_live() {
  local p=""
  p="$(detect_live_port || true)"
  if [ -z "$p" ]; then
    echo "[apostate-verify] FAIL: Apostate HTTP API not responding on :18990 or :8080 (check $LOG_FILE)"
    tail -n 20 "$LOG_FILE" 2>/dev/null || tail -n 20 /tmp/apostate-agent.log 2>/dev/null || true
    return 1
  fi
  local h ah frame_sz="0" frame_magic="" inp="" wd_pid="" vf="${RUNTIME_DIR}/.verify_frame.$$.jpg"
  h="$(http_get_str "http://127.0.0.1:${p}/api/health" || true)"
  ah="$(http_get_str "http://127.0.0.1:${p}/aaio/v1/health" || true)"
  if http_get_file "http://127.0.0.1:${p}/frame.jpg" "$vf" 2>/dev/null; then
    frame_sz="$(wc -c < "$vf" | tr -d ' ')"
    frame_magic="$(od -An -tx1 -N3 "$vf" 2>/dev/null | tr -d ' \n' || true)"
    rm -f "$vf"
  fi
  if command -v curl >/dev/null 2>&1; then
    inp="$(curl -fsS --max-time 5 -X POST "http://127.0.0.1:${p}/input" -H "Content-Type: application/json" -d '{"action":"mouse_move","x":200,"y":200}' 2>/dev/null || true)"
  fi
  wd_pid="$(cat "$WD_PID_FILE" 2>/dev/null || cat /tmp/apostate-watchdog.pid 2>/dev/null || echo none)"
  echo "[apostate-verify] PORT=$p WD_PID=$wd_pid"
  echo "[apostate-verify] HEALTH=$h"
  echo "[apostate-verify] CAPS_0177_0178=$(echo "$ah" | grep -q '0177-linux-posix-control-plane-lowram' && echo "$ah" | grep -q '0178-linux-compositor-screenshot-vnc-cursor' && echo PASS || echo FAIL)"
  echo "[apostate-verify] FRAME_JPG=${frame_sz}B magic=${frame_magic}"
  echo "[apostate-verify] INPUT=${inp:-skipped}"
  if echo "$h" | grep -q '"browser_healthy":true' && [ "${frame_magic}" = "ffd8ff" ]; then
    echo "[apostate-verify] STATUS=READY"
    return 0
  fi
  echo "[apostate-verify] STATUS=STARTING_OR_DEGRADED"
  return 1
}

if [ "$ACTION" = "stop" ]; then
  stop_all
  exit 0
fi

if [ "$ACTION" = "verify" ]; then
  verify_live
  exit $?
fi

# Fast idempotent check for Muse VM hooks / cron (`--ensure`)
if [ "$ACTION" = "ensure" ]; then
  LIVE_P="$(detect_live_port || true)"
  if [ -n "$LIVE_P" ]; then
    if http_get_str "http://127.0.0.1:${LIVE_P}/api/health" | grep -q '"browser_healthy":true'; then
      echo "[apostate-ensure] OK port=${LIVE_P} browser_healthy=true"
      exit 0
    fi
  fi
  echo "[apostate-ensure] Apostate not ready; reviving from ${INSTALL_DIR} ..."
fi

# --- 1. Architecture check ---
ARCH="$(uname -m 2>/dev/null || echo x86_64)"
if [ "$ARCH" != "x86_64" ] && [ "$ARCH" != "amd64" ]; then
  echo "[apostate-bootstrap] ERROR: unsupported arch '$ARCH' (x86_64 required)" >&2
  exit 1
fi

# --- 2. Build ordered multi-mirror candidate list (HF <-> lab.mc.is <-> mc.is) ---
if command -v zstd >/dev/null 2>&1; then
  BUNDLE_NAME="apostate-linux-agent-x64.tar.zst"
else
  BUNDLE_NAME="apostate-linux-agent-x64.tar.gz"
fi

CANDIDATE_URLS=()
if [ -n "$BUNDLE_URL" ]; then
  if ! command -v zstd >/dev/null 2>&1 && [ "${BUNDLE_URL%.tar.zst}" != "$BUNDLE_URL" ]; then
    BUNDLE_URL="${BUNDLE_URL%.tar.zst}.tar.gz"
  fi
  CANDIDATE_URLS+=("$BUNDLE_URL")
  BN="$(basename "$BUNDLE_URL")"
  CANDIDATE_URLS+=("${DEFAULT_LAB_BASE}/${BN}" "${DEFAULT_MC_BASE}/${BN}")
elif [ "$MIRROR_PREF" = "lab" ] || [ "$MIRROR_PREF" = "mc" ]; then
  CANDIDATE_URLS+=("${DEFAULT_LAB_BASE}/${BUNDLE_NAME}" "${DEFAULT_MC_BASE}/${BUNDLE_NAME}" "${DEFAULT_HF_BASE}/${BUNDLE_NAME}")
else
  CANDIDATE_URLS+=("${DEFAULT_HF_BASE}/${BUNDLE_NAME}" "${DEFAULT_LAB_BASE}/${BUNDLE_NAME}" "${DEFAULT_MC_BASE}/${BUNDLE_NAME}")
fi

# --- 3. Choose disk-safe staging base (avoids /tmp tmpfs 512M "No space left on device") ---
mkdir -p "$(dirname "$INSTALL_DIR")"
STAGE_BASE="$(dirname "$INSTALL_DIR")"
if [ -n "${TMPDIR:-}" ] && [ -d "${TMPDIR}" ] && [ -w "${TMPDIR}" ]; then
  TMP_AVAIL_KB="$(df -Pk "${TMPDIR}" 2>/dev/null | awk 'NR==2 {print $4}' || echo 0)"
  if [ "${TMP_AVAIL_KB:-0}" -ge 1048576 ] 2>/dev/null; then
    STAGE_BASE="${TMPDIR}"
  fi
fi

# --- 4. Download & extract bundle with multi-mirror fallback ---
if [ "$FORCE_UPDATE" = "1" ] && [ -d "$INSTALL_DIR" ]; then
  stop_all || true
  rm -rf "$INSTALL_DIR"
fi

if [ ! -x "$INSTALL_DIR/apostate" ]; then
  TMP_ARC=""
  STAGE_DIR="${STAGE_BASE}/.apostate-stage.$$"
  cleanup_stage() {
    [ -n "${TMP_ARC:-}" ] && rm -f "$TMP_ARC" 2>/dev/null || true
    rm -rf "$STAGE_DIR" 2>/dev/null || true
  }
  trap cleanup_stage EXIT

  DL_OK=0
  STAGE_FSTYPE="$(df -PT "$STAGE_BASE" 2>/dev/null | awk 'NR==2 {print $2}' || echo "")"
  STAGE_AVAIL_KB="$(df -Pk "$STAGE_BASE" 2>/dev/null | awk 'NR==2 {print $4}' || echo 0)"
  USE_STREAM="0"
  if command -v curl >/dev/null 2>&1 && { [ "$STAGE_FSTYPE" = "tmpfs" ] || [ "${STAGE_AVAIL_KB:-0}" -lt 3145728 ] 2>/dev/null; }; then
    USE_STREAM="1"
  fi

  for u in "${CANDIDATE_URLS[@]}"; do
    rm -rf "$STAGE_DIR" && mkdir -p "$STAGE_DIR"
    if [ "$USE_STREAM" = "1" ]; then
      echo "[apostate-bootstrap] Streaming extract $u directly into $STAGE_DIR (fs=${STAGE_FSTYPE:-unknown}, saves 190MB RAM) ..."
      case "$u" in
        *.tar.gz|*.tgz)
          if curl -fsSL --retry 2 --connect-timeout 8 --max-time 240 "$u" 2>/dev/null | tar -xz -C "$STAGE_DIR" 2>/dev/null; then
            if [ -x "$STAGE_DIR/apostate-linux-agent-x64/apostate" ] || [ -x "$STAGE_DIR/apostate" ]; then
              DL_OK=1
              break
            fi
          fi
          ;;
        *)
          if command -v zstd >/dev/null 2>&1 && curl -fsSL --retry 2 --connect-timeout 8 --max-time 240 "$u" 2>/dev/null | zstd -dc 2>/dev/null | tar -x -C "$STAGE_DIR" 2>/dev/null; then
            if [ -x "$STAGE_DIR/apostate-linux-agent-x64/apostate" ] || [ -x "$STAGE_DIR/apostate" ]; then
              DL_OK=1
              break
            fi
          fi
          ;;
      esac
      echo "[apostate-bootstrap] Stream mirror failed or blocked: $u — trying next mirror..." >&2
      continue
    fi

    case "$u" in
      *.tar.gz|*.tgz) TMP_ARC="${STAGE_BASE}/.apostate-bundle.$$.tar.gz" ;;
      *)              TMP_ARC="${STAGE_BASE}/.apostate-bundle.$$.tar.zst" ;;
    esac
    echo "[apostate-bootstrap] Downloading $u (staging in $STAGE_BASE) ..."
    if http_get_file "$u" "$TMP_ARC" 2>/dev/null; then
      arc_sz="$(wc -c < "$TMP_ARC" 2>/dev/null | tr -d ' ' || echo 0)"
      if [ "${arc_sz:-0}" -gt 10000000 ]; then
        echo "[apostate-bootstrap] Downloaded ${arc_sz} bytes from $u"
        case "$TMP_ARC" in
          *.tar.gz|*.tgz)
            tar -xzf "$TMP_ARC" -C "$STAGE_DIR"
            ;;
          *)
            if command -v zstd >/dev/null 2>&1; then
              tar --use-compress-program=zstd -xf "$TMP_ARC" -C "$STAGE_DIR"
            else
              tar -xf "$TMP_ARC" -C "$STAGE_DIR"
            fi
            ;;
        esac
        rm -f "$TMP_ARC"
        DL_OK=1
        break
      fi
    fi
    echo "[apostate-bootstrap] Mirror failed or blocked: $u — trying next mirror..." >&2
    rm -f "$TMP_ARC" 2>/dev/null || true
  done

  if [ "$DL_OK" != "1" ]; then
    echo "[apostate-bootstrap] ERROR: all download mirrors failed (checked HF, lab.mc.is, mc.is)." >&2
    exit 1
  fi

  if [ -d "$STAGE_DIR/apostate-linux-agent-x64" ]; then
    rm -rf "$INSTALL_DIR"
    mv "$STAGE_DIR/apostate-linux-agent-x64" "$INSTALL_DIR"
  else
    rm -rf "$INSTALL_DIR"
    mv "$STAGE_DIR" "$INSTALL_DIR"
  fi
  rm -rf "$STAGE_DIR"
  trap - EXIT
  chmod +x "$INSTALL_DIR/apostate" "$INSTALL_DIR/apostate-browser" 2>/dev/null || true
fi

if [ ! -x "$INSTALL_DIR/apostate" ]; then
  echo "[apostate-bootstrap] ERROR: $INSTALL_DIR/apostate not found after extract." >&2
  exit 1
fi

# Persist runtime directory & local bootstrap script inside sibling .apostate-runtime (survives VM replace & --update)
mkdir -p "$RUNTIME_DIR"
if [ -f "${BASH_SOURCE[0]:-}" ] && [ "${BASH_SOURCE[0]}" != "$PERSIST_BOOTSTRAP" ]; then
  cp -f "${BASH_SOURCE[0]}" "$PERSIST_BOOTSTRAP" 2>/dev/null || true
  chmod +x "$PERSIST_BOOTSTRAP" 2>/dev/null || true
elif [ ! -s "$PERSIST_BOOTSTRAP" ]; then
  http_get_file "${DEFAULT_LAB_BASE}/bootstrap-linux-cloud.sh" "$PERSIST_BOOTSTRAP" 2>/dev/null || \
    http_get_file "${DEFAULT_HF_BASE}/bootstrap-linux-cloud.sh" "$PERSIST_BOOTSTRAP" 2>/dev/null || true
  chmod +x "$PERSIST_BOOTSTRAP" 2>/dev/null || true
fi

# --- 5. Runtime environment configuration (Same-Hardware-Class + Auto-Reclaim + Auto-Port) ---
if [ -n "${PORT:-}" ]; then
  export PORT
fi
export APOSTATE_RECLAIM_LEGACY="${APOSTATE_RECLAIM_LEGACY:-1}"
export APOSTATE_TS_MODE="${APOSTATE_TS_MODE:-auto}"
if [ -z "${AAIO_ZERO_GPU_MODE:-}" ]; then
  if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi -L >/dev/null 2>&1; then
    export AAIO_ZERO_GPU_MODE="0"
  else
    export AAIO_ZERO_GPU_MODE="1"
  fi
fi
export APOSTATE_BROWSER_BIN="${APOSTATE_BROWSER_BIN:-$INSTALL_DIR/apostate-browser}"

echo "[apostate-bootstrap] Launching $INSTALL_DIR/apostate (PORT=${PORT:-auto}, RECLAIM=$APOSTATE_RECLAIM_LEGACY, TS_MODE=$APOSTATE_TS_MODE, ZERO_GPU=$AAIO_ZERO_GPU_MODE, RUNTIME=$RUNTIME_DIR)"

# --- 6. Launch with 2-tier self-healing watchdog (persisted in sibling RUNTIME_DIR, clean /tmp) ---
if [ "$WATCHDOG" = "0" ]; then
  exec "$INSTALL_DIR/apostate"
fi

for pf in "$WD_PID_FILE" "/tmp/apostate-watchdog.pid"; do
  if [ -f "$pf" ]; then
    OLD_WD="$(cat "$pf" 2>/dev/null || true)"
    if [ -n "$OLD_WD" ] && [ "$OLD_WD" != "$$" ]; then
      kill "$OLD_WD" 2>/dev/null || true
    fi
  fi
done
rm -f /tmp/apostate-watchdog.pid /tmp/apostate-watchdog-runner.sh /tmp/apostate-agent.log 2>/dev/null || true

cat > "$WATCHDOG_SCRIPT" <<EOF
#!/usr/bin/env bash
set -u
export APOSTATE_RECLAIM_LEGACY="${APOSTATE_RECLAIM_LEGACY}"
export APOSTATE_TS_MODE="${APOSTATE_TS_MODE}"
export AAIO_ZERO_GPU_MODE="${AAIO_ZERO_GPU_MODE}"
export APOSTATE_BROWSER_BIN="${APOSTATE_BROWSER_BIN}"
export APOSTATE_RUNTIME_DIR="${RUNTIME_DIR}"
${PORT:+export PORT="${PORT}"}
${APOSTATE_PROFILE_DIR:+export APOSTATE_PROFILE_DIR="${APOSTATE_PROFILE_DIR}"}
${MOTION_AGENT_ID:+export MOTION_AGENT_ID="${MOTION_AGENT_ID}"}
${MOTION_MCP_URL:+export MOTION_MCP_URL="${MOTION_MCP_URL}"}
${MOTION_API_KEY:+export MOTION_API_KEY="${MOTION_API_KEY}"}
${APOSTATE_TS_AUTHKEY:+export APOSTATE_TS_AUTHKEY="${APOSTATE_TS_AUTHKEY}"}
mkdir -p "${RUNTIME_DIR}"
echo "\$\$" > "${WD_PID_FILE}"
backoff=2
while true; do
  echo "[\$(date -u +%FT%TZ 2>/dev/null || echo now)] [apostate-watchdog] starting ${INSTALL_DIR}/apostate ..."
  t0=\$(date +%s)
  "${INSTALL_DIR}/apostate"
  rc=\$?
  t1=\$(date +%s)
  ran=\$((t1 - t0))
  [ "\$ran" -ge 30 ] && backoff=2
  echo "[\$(date -u +%FT%TZ 2>/dev/null || echo now)] [apostate-watchdog] exited rc=\$rc uptime=\${ran}s; restarting in \${backoff}s ..."
  sleep "\$backoff"
  [ "\$backoff" -lt 15 ] && backoff=\$((backoff + 2))
done
EOF
chmod +x "$WATCHDOG_SCRIPT"

# Optional cron persistence across reboots/VM replaces (--install-cron or APOSTATE_INSTALL_CRON=1)
if [ "$INSTALL_CRON" = "1" ] && command -v crontab >/dev/null 2>&1 && [ -x "$PERSIST_BOOTSTRAP" ]; then
  CRON_CMD="APOSTATE_INSTALL_DIR='${INSTALL_DIR}' bash '${PERSIST_BOOTSTRAP}' --ensure >/dev/null 2>&1"
  (crontab -l 2>/dev/null | grep -v "apostate-ensure-cron" || true; \
   echo "@reboot ${CRON_CMD} # apostate-ensure-cron"; \
   echo "*/2 * * * * ${CRON_CMD} # apostate-ensure-cron") | crontab - 2>/dev/null || true
  echo "[apostate-bootstrap] Installed crontab @reboot + */2 ensure hook."
fi

if [ "$FOREGROUND" = "1" ]; then
  exec bash "$WATCHDOG_SCRIPT"
fi

if command -v setsid >/dev/null 2>&1; then
  setsid bash "$WATCHDOG_SCRIPT" >> "$LOG_FILE" 2>&1 </dev/null &
else
  nohup bash "$WATCHDOG_SCRIPT" >> "$LOG_FILE" 2>&1 </dev/null &
fi
echo "[apostate-bootstrap] Detached self-healing watchdog started (log: $LOG_FILE)"

# --- 7. Built-in post-launch readiness verification ---
if [ "$WAIT_READY_SEC" -gt 0 ] 2>/dev/null; then
  READY_PORT=""
  i=0
  while [ "$i" -lt "$WAIT_READY_SEC" ]; do
    READY_PORT="$(detect_live_port || true)"
    if [ -n "$READY_PORT" ]; then
      if http_get_str "http://127.0.0.1:${READY_PORT}/api/health" | grep -q '"browser_healthy":true'; then
        break
      fi
    fi
    sleep 1
    i="$((i + 1))"
  done
  verify_live || true
fi
