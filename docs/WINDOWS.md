# Hướng Dẫn Triển Khai Apostate Agent Trên Windows x64 (`SIagent`)

Gói `apostate-windows-agent-x64.zip` (211,3 MB) chứa đầy đủ:
- `apostate.exe` (`v2026.12.29.3`, Go agent dùng chung 100% logic với bản Linux + hotkey Win32).
- Trình duyệt **Apostate Chromium `155.0.8059.31` Windows x64** bản gọn kèm patch parity `0178-compositor-screenshot-vnc-cursor`.

---

## 1. Triển Khai 1 Lệnh (PowerShell — Có Dự Phòng `lab.mc.is`)

### Mặc định (tự thử HuggingFace -> tự fallback sang `https://lab.mc.is/assets` -> `https://mc.is/assets`)
```powershell
git clone --depth 1 https://github.com/amcisvn/SIagent.git "$env:TEMP\SIagent"; powershell -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\SIagent\scripts\deploy.ps1"
```

### Máy bị chặn HuggingFace: tải thẳng qua `lab.mc.is`
```powershell
$env:APOSTATE_MIRROR="lab"; irm "https://lab.mc.is/assets/bootstrap-windows.ps1" | iex
```
Link gói Windows dự phòng trực tiếp:
- `https://lab.mc.is/assets/apostate-windows-agent-x64.zip`
- `https://lab.mc.is/assets/bootstrap-windows.ps1`

### Tự khởi động cùng Windows (Scheduled Task `ONLOGON`)
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\SIagent\scripts\deploy.ps1" -InstallTask
```

---

## 2. Cổng Mặc Định & An Toàn Không Xung Đột

| Dịch vụ | Biến môi trường | Mặc định |
|---|---|---|
| HTTP + Desktop UI + AAIO | `PORT` | `18980` |
| RFB VNC nội bộ | `APOSTATE_VNC_PORT` | `15901` |
| noVNC WebSocket | `APOSTATE_NOVNC_PORT` | `16080` |
| SOCKS5 Proxy | `MOTION_CORE_SOCKS5_PORT` | `11085` |
| Mirror ưu tiên | `APOSTATE_MIRROR` | `auto` (`lab` để đi thẳng `lab.mc.is`) |
| Thư mục cài đặt | `APOSTATE_INSTALL_DIR` | `%LOCALAPPDATA%\SIagent\apostate-windows-agent-x64` |
| Thư mục profile | `APOSTATE_PROFILE_DIR` | `%LOCALAPPDATA%\SIagent\profile` |
| Log watchdog & agent | `APOSTATE_LOG_FILE` | `%LOCALAPPDATA%\SIagent\apostate-windows.log` |

- File zip tải về và giải nén tạm được đặt cạnh `APOSTATE_INSTALL_DIR` (cùng phân vùng ổ đĩa), không đụng production `:8790/:8796/:8797/:3080/:11100/:18790`.

---

## 3. Tự Nhận GPU & Tailscale

- **GPU (`AAIO_ZERO_GPU_MODE`):** tự dò qua `Win32_VideoController` (`0` nếu có GPU thật, `1` nếu là VM/VPS không GPU).
- **Tailscale (`APOSTATE_TS_MODE=auto`):** tự bật `tsnet` nhúng nếu máy chưa cài Tailscale; truyền `$env:APOSTATE_TS_AUTHKEY="tskey-auth-..."` nếu cần đổi khóa.

---

## 4. Kiểm Chứng Sau Cài Đặt

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\deploy.ps1 -Verify
python .\scripts\verify.py 18980
```
Mở trực tiếp Desktop UI cục bộ: `http://127.0.0.1:18980/desktop`
