# Hướng Dẫn Triển Khai Apostate Agent Trên Windows x64 (`SIagent`)

Gói `apostate-windows-agent-x64.zip` chứa đầy đủ:
- `apostate.exe` (`v2026.12.29.3`, Go agent dùng chung 100% logic với bản Linux + hotkey Win32).
- Trình duyệt **Apostate Chromium `155.0.8059.31` Windows x64** bản gọn kèm patch parity `0178-compositor-screenshot-vnc-cursor` (`/aaio/v1/tabs/screenshot`, `AaioBitmapCursorState`, `/aaio/v1/visual_cursor`).

---

## 1. Triển Khai 1 Lệnh (PowerShell)

### Từ kho Git `SIagent`
```powershell
git clone --depth 1 https://github.com/amcisvn/SIagent.git "$env:TEMP\SIagent"; powershell -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\SIagent\scripts\deploy.ps1"
```

### Không cần `git` (tải trực tiếp từ GitHub)
```powershell
irm "https://raw.githubusercontent.com/amcisvn/SIagent/main/scripts/deploy.ps1" | iex
```

### Tự khởi động cùng Windows (Scheduled Task `ONLOGON`)
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\SIagent\scripts\deploy.ps1" -InstallTask
```

---

## 2. Cổng Mặc Định & An Toàn Không Xung Đột

Để triển khai an toàn cả trên máy Windows trắng lẫn máy đang chạy Control Center / Apostate Engine production (`:8790`, `:8796`, `:8797`, `:3080`, `:11100`, `:18790`), `deploy.ps1` mặc định dùng bộ cổng riêng và thư mục profile riêng:

| Dịch vụ | Biến môi trường | Mặc định |
|---|---|---|
| HTTP + Desktop UI + AAIO | `PORT` | `18980` |
| RFB VNC nội bộ | `APOSTATE_VNC_PORT` | `15901` |
| noVNC WebSocket | `APOSTATE_NOVNC_PORT` | `16080` |
| SOCKS5 Proxy | `MOTION_CORE_SOCKS5_PORT` | `11085` |
| Thư mục cài đặt | `APOSTATE_INSTALL_DIR` | `%LOCALAPPDATA%\SIagent\apostate-windows-agent-x64` |
| Thư mục profile | `APOSTATE_PROFILE_DIR` | `%LOCALAPPDATA%\SIagent\profile` |
| Log watchdog & agent | `APOSTATE_LOG_FILE` | `%LOCALAPPDATA%\SIagent\apostate-windows.log` |

- Khi chạy `deploy.ps1 -Stop`, script **chỉ** dừng watchdog của SIagent, `apostate.exe` và tiến trình `chrome.exe` nằm trong `APOSTATE_INSTALL_DIR`; không bao giờ đóng trình duyệt hay dịch vụ production khác trên máy.

---

## 3. Tự Nhận GPU & Tailscale

- **GPU (`AAIO_ZERO_GPU_MODE`):** tự dò qua `Win32_VideoController` (`0` nếu có GPU NVIDIA/AMD/Intel thật, `1` nếu là VPS/VM chỉ có Basic Display Adapter). Có thể ép thủ công qua `$env:AAIO_ZERO_GPU_MODE = "1"`.
- **Tailscale (`APOSTATE_TS_MODE=auto`):** nếu máy Windows chưa cài Tailscale, binary tự bật `tsnet` nhúng để xuất hiện ngay trên mạng Tailscale và Control Center `Desktop Grid`.

---

## 4. Kiểm Chứng Sau Cài Đặt

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\deploy.ps1 -Verify
```
Hoặc dùng công cụ Python đa nền tảng:
```powershell
python .\scripts\verify.py 18980
```
Mở trực tiếp Desktop UI cục bộ: `http://127.0.0.1:18980/desktop`
