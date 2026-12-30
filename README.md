# SIagent — Apostate Agent (Linux x86_64 & Windows x64)

Download and startup scripts for Apostate Agent (`apostate` + bundled Chromium runtime) on Linux x86_64 and Windows x64.

## 1. Download Links

| Platform | File | Primary (`lab.mc.is`) | Mirror (HuggingFace) |
|---|---|---|---|
| Manifest (version & SHA-256) | `apostate-version.json` / `version.json` | `https://lab.mc.is/assets/apostate-version.json` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/version.json` |
| Linux x64 bundle (`zstd`) | `apostate-linux-agent-x64.tar.zst` | `https://lab.mc.is/assets/apostate-linux-agent-x64.tar.zst` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/apostate-linux-agent-x64.tar.zst` |
| Linux x64 bundle (`gzip`) | `apostate-linux-agent-x64.tar.gz` | `https://lab.mc.is/assets/apostate-linux-agent-x64.tar.gz` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/apostate-linux-agent-x64.tar.gz` |
| Linux x64 binary | `apostate-agent-linux-x64` | `https://lab.mc.is/assets/apostate-agent-linux-x64` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/apostate-agent-linux-x64?download=true` |
| Windows x64 bundle | `apostate-windows-agent-x64.zip` | `https://lab.mc.is/assets/apostate-windows-agent-x64.zip` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/apostate-windows-agent-x64.zip` |
| Windows x64 binary | `apostate-agent-windows-x64.exe` | `https://lab.mc.is/assets/apostate-agent-windows-x64.exe` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/apostate-agent-windows-x64.exe?download=true` |

## 2. Linux Quick Start

```bash
git clone --depth 1 https://github.com/amcisvn/SIagent.git SIagent
cd SIagent
APOSTATE_MIRROR=lab bash scripts/deploy.sh
```

Or download and run manually without `git`: see [docs/LINUX.md](docs/LINUX.md).

Common subcommands:

```bash
bash scripts/deploy.sh --verify
bash scripts/deploy.sh --ensure
bash scripts/deploy.sh --update
bash scripts/deploy.sh --stop
```

## 3. Windows Quick Start

```powershell
git clone --depth 1 https://github.com/amcisvn/SIagent.git SIagent
cd SIagent
powershell -NoProfile -File .\scripts\deploy.ps1
```

Common switches:

```powershell
powershell -NoProfile -File .\scripts\deploy.ps1 -Verify
powershell -NoProfile -File .\scripts\deploy.ps1 -Update
powershell -NoProfile -File .\scripts\deploy.ps1 -Stop
```

Details: [docs/WINDOWS.md](docs/WINDOWS.md).

## 4. Health Verification

```bash
curl -sS http://127.0.0.1:18990/api/health
python3 scripts/verify.py
```

Expected fields: `"status":"ok"`, `"browser_healthy":true`, `"core_ready":true`, `"desktop_ready":true`.
