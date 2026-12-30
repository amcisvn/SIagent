# Apostate Agent — Windows x64 Setup

## 1. Files & Mirrors

| File | Primary (`lab.mc.is`) | Mirror (HuggingFace) |
|---|---|---|
| Manifest (`SHA-256`) | `https://lab.mc.is/assets/apostate-version.json` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/version.json` |
| Windows bundle (`.zip`) | `https://lab.mc.is/assets/apostate-windows-agent-x64.zip` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/apostate-windows-agent-x64.zip` |
| Windows binary (`.exe`) | `https://lab.mc.is/assets/apostate-agent-windows-x64.exe` | `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/apostate-agent-windows-x64.exe?download=true` |
| Installer script | `https://lab.mc.is/assets/bootstrap-windows.ps1` | `https://raw.githubusercontent.com/amcisvn/SIagent/main/scripts/deploy.ps1` |

## 2. Install & Run (PowerShell)

```powershell
git clone --depth 1 https://github.com/amcisvn/SIagent.git SIagent
cd SIagent
powershell -NoProfile -File .\scripts\deploy.ps1
```

Or download `bootstrap-windows.ps1` directly:

```powershell
Invoke-WebRequest -Uri "https://lab.mc.is/assets/bootstrap-windows.ps1" -OutFile ".\bootstrap-windows.ps1"
$env:APOSTATE_MIRROR = "lab"
powershell -NoProfile -File .\bootstrap-windows.ps1
```

## 3. Default Ports & Paths

| Setting | Variable | Default |
|---|---|---|
| HTTP + Desktop UI | `PORT` | `18980` |
| Local VNC | `APOSTATE_VNC_PORT` | `15901` |
| noVNC WebSocket | `APOSTATE_NOVNC_PORT` | `16080` |
| SOCKS5 Proxy | `MOTION_CORE_SOCKS5_PORT` | `11085` |
| Install directory | `APOSTATE_INSTALL_DIR` | `%LOCALAPPDATA%\SIagent\apostate-windows-agent-x64` |
| Profile directory | `APOSTATE_PROFILE_DIR` | `%LOCALAPPDATA%\SIagent\profile` |
| Log file | `APOSTATE_LOG_FILE` | `%LOCALAPPDATA%\SIagent\apostate-windows.log` |

## 4. Verification

```powershell
Invoke-RestMethod http://127.0.0.1:18980/api/health
python .\scripts\verify.py 18980
```
