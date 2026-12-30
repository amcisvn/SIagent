# Apostate Agent — Linux x86_64 Setup

## 1. Files & Mirrors

| File | Primary (`lab.mc.is`) | Mirror (HuggingFace) |
|---|---|---|
| Manifest (`SHA-256`) | `https://lab.mc.is/assets/apostate-version.json` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/version.json` |
| Full bundle (`zstd`) | `https://lab.mc.is/assets/apostate-linux-agent-x64.tar.zst` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/apostate-linux-agent-x64.tar.zst` |
| Full bundle (`gzip`) | `https://lab.mc.is/assets/apostate-linux-agent-x64.tar.gz` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/apostate-linux-agent-x64.tar.gz` |
| Latest binary (`apostate`) | `https://lab.mc.is/assets/apostate-agent-linux-x64` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/apostate-agent-linux-x64?download=true` |
| Installer script | `https://lab.mc.is/assets/bootstrap-linux-cloud.sh` | `https://raw.githubusercontent.com/amcisvn/SIagent/main/scripts/bootstrap-linux.sh` |

## 2. Manual Download, Verify & Run

```bash
INSTALL_DIR="${APOSTATE_INSTALL_DIR:-$HOME/workspace/apostate-linux-agent-x64}"
RUNTIME_DIR="$(dirname "$INSTALL_DIR")/.apostate-runtime"
mkdir -p "$INSTALL_DIR" "$RUNTIME_DIR"

# 1. Download manifest and full bundle
curl -fsSL https://lab.mc.is/assets/apostate-version.json -o "$RUNTIME_DIR/apostate-version.json"
curl -fsSL https://lab.mc.is/assets/apostate-linux-agent-x64.tar.zst -o "$RUNTIME_DIR/bundle.tar.zst"

# 2. Extract bundle into persistent directory
tar --use-compress-program=zstd -xf "$RUNTIME_DIR/bundle.tar.zst" -C "$(dirname "$INSTALL_DIR")"
chmod +x "$INSTALL_DIR/apostate" "$INSTALL_DIR/apostate-browser"

# 3. Update apostate binary to latest version and check SHA-256
curl -fsSL https://lab.mc.is/assets/apostate-agent-linux-x64 -o "$INSTALL_DIR/apostate.new"
sha256sum "$INSTALL_DIR/apostate.new"
mv "$INSTALL_DIR/apostate.new" "$INSTALL_DIR/apostate"
chmod +x "$INSTALL_DIR/apostate"

# 4. Start agent
MOTION_AGENT_PREFIX=muse \
MOTION_AGENT_IDENTITY_FILE="$RUNTIME_DIR/identity.json" \
APOSTATE_BROWSER_BIN="$INSTALL_DIR/apostate-browser" \
nohup "$INSTALL_DIR/apostate" >> "$RUNTIME_DIR/apostate-agent.log" 2>&1 &
```

If `zstd` is unavailable, download `apostate-linux-agent-x64.tar.gz` and extract with `tar -xzf`.

## 3. Installer Script Usage

```bash
curl -fsSL https://lab.mc.is/assets/bootstrap-linux-cloud.sh -o ./bootstrap-linux.sh
chmod +x ./bootstrap-linux.sh
APOSTATE_MIRROR=lab bash ./bootstrap-linux.sh
```

Subcommands: `--ensure`, `--update`, `--verify`, `--stop`.

## 4. Environment Variables

| Variable | Default | Description |
|---|---|---|
| `APOSTATE_MIRROR` | `auto` | `auto` or `lab` |
| `APOSTATE_INSTALL_DIR` | auto | Target install directory |
| `APOSTATE_RUNTIME_DIR` | `../.apostate-runtime` | Logs, PID, and identity file directory |
| `MOTION_AGENT_PREFIX` | auto | Prefix for generated `agent_id` (e.g. `muse`, `codex`, `colab`) |
| `MOTION_AGENT_ID` | auto | Explicit fixed `agent_id` |
| `MOTION_AGENT_IDENTITY_FILE` | `~/.motion/agent-cloudrun-identity.json` | Path to persist `agent_id` and token |
| `PORT` | `18990` / `8080` | Local HTTP API port |
| `AAIO_ZERO_GPU_MODE` | auto | `1` without GPU, `0` with NVIDIA GPU |

## 5. Health Check

```bash
curl -sS http://127.0.0.1:18990/api/health
tail -n 30 "$RUNTIME_DIR/apostate-agent.log"
```
