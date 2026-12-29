# Hướng Dẫn Triển Khai Apostate Agent Trên Linux (`SIagent`)

Tài liệu chi tiết cho tất cả máy Linux x86_64: **Codex**, **Muse AI VM**, **CloudRun Dev/Pre (gVisor)**, **Google Colab (L4/T4)**, **Kaggle (2xT4/CPU)** và **VPS Ubuntu/Debian trắng**.

---

## 1. Lệnh Triển Khai

### Từ kho Git `SIagent`
```bash
git clone --depth 1 https://github.com/amcisvn/SIagent.git /tmp/SIagent && bash /tmp/SIagent/scripts/deploy.sh
```

### Nâng cấp bắt buộc lên bản mới nhất
```bash
bash /tmp/SIagent/scripts/deploy.sh --update
```

### Không cần `git` (tải thẳng script từ GitHub raw)
```bash
curl -fsSL "https://raw.githubusercontent.com/amcisvn/SIagent/main/scripts/bootstrap-linux.sh" | bash
```

---

## 2. Hành Vi Tự Động Theo Môi Trường

| Loại máy | Thư mục cài mặc định | Gói tải tự động | Cổng HTTP | GPU (`AAIO_ZERO_GPU_MODE`) | Tailscale (`APOSTATE_TS_MODE=auto`) |
|---|---|---|---|---|---|
| **Codex / Muse VM** | `/home/hatch/workspace/apostate-linux-agent-x64` hoặc `/workspace/...` | `.tar.zst` | `:8080` hoặc `:18990` | Tự dò `nvidia-smi` | Tái dùng `tailscaled` host hoặc bật `tsnet` nhúng |
| **CloudRun Dev/Pre (gVisor)** | `$HOME/apostate-linux-agent-x64` | `.tar.gz` (không cần `zstd`) | Tự tránh `nginx :8080` & `server.ts :3000` -> `:18990` | `1` (SwiftShader) | Tái dùng `tailscaled` host hoặc bật `tsnet` |
| **Google Colab** | `/content/apostate-linux-agent-x64` | `.tar.zst` | Tự tránh `datalab :8080` -> `:18990` | `0` (NVIDIA thật) | Tái dùng `tailscaled` host hoặc bật `tsnet` |
| **Kaggle** | `/kaggle/working/apostate-linux-agent-x64` | `.tar.zst` | `:8080` hoặc `:18990` | `0` trên 2xT4, `1` trên CPU | Tự bật `tsnet` nhúng |
| **VPS trắng** | `$HOME/apostate-linux-agent-x64` | `.tar.zst` / `.tar.gz` | `:8080` hoặc `:18990` | Tự dò `nvidia-smi` | Tự bật `tsnet` nhúng |

---

## 3. Tự Đóng Hệ Thống Cũ (`APOSTATE_RECLAIM_LEGACY=1`)

Binary `apostate` tích hợp sẵn `reclaimLegacyLinuxServices()` bằng Go thuần (đọc trực tiếp `/proc` và `/proc/net/tcp{,6}`):

- **Tự đóng:** `chrome`, `google-chrome`, `chromium`, `opera`, `firefox`, `msedge`, `brave`, `Xvfb`, `Xvnc`, `Xtigervnc`, `x11vnc`, `websockify`, `xfce4-*`, `fluxbox`, `openbox`, `aaio_socks5_daemon.cjs`, `codex_socks_tunnel.py`, `http_worker.py`, `muse_agent.py`, `agent_watchdog.py`, `desktop_bridge.py`, bản `apostate`/`apostate-browser` cũ.
- **Bảo vệ tuyệt đối:** `nginx`, `control-plane-api`, `cloud_sql_proxy`, `server.ts`, `datalab`, `jupyter-server`, `kernel_manager_proxy`, `sshd`, `tailscaled`, `cloudflared`, `systemd`, `docker-init` và toàn bộ chuỗi tiến trình cha của shell hiện tại.

---

## 4. Kiến Trúc Nội Bộ & Watchdog 2 Tầng

- **HTTP + Desktop + AAIO:** `:18990` hoặc `:8080` (`/desktop`, `/tester2/desktop`, `/frame.jpg`, `/input`, `/api/health`, `/aaio/v1/*`, `/api/shell/exec`)
- **Zero-Xvfb RFB VNC:** `127.0.0.1:5901`
- **Built-in noVNC WebSocket:** `0.0.0.0:6080/websockify`
- **Built-in SOCKS5:** `0.0.0.0:1085`
- **Watchdog Tầng 1:** `/tmp/apostate-watchdog-runner.sh` (`/tmp/apostate-watchdog.pid`, log `/tmp/apostate-agent.log`)
- **Watchdog Tầng 2:** `browser_watchdog` bên trong `apostate` tự giữ `apostate-browser` sống và kiểm soát RAM.

---

## 5. Biến Môi Trường Tùy Chọn

| Biến | Mặc định | Ý nghĩa |
|---|---|---|
| `APOSTATE_FORCE_UPDATE` | `0` | `1` = xóa thư mục cũ và tải lại gói mới nhất |
| `APOSTATE_RECLAIM_LEGACY` | `1` | `1` = tự dọn dịch vụ cũ; `0` = tắt |
| `PORT` | Tự động (`8080`/`18990`) | Chỉ định cổng HTTP |
| `APOSTATE_TS_MODE` | `auto` | `auto`, `embed`, `off` |
| `AAIO_ZERO_GPU_MODE` | Tự dò `nvidia-smi` | `1` = SwiftShader (0 MiB VRAM), `0` = GPU thật |
| `APOSTATE_WATCHDOG` | `1` | `1` = bật watchdog tầng 1; `0` = chạy trực tiếp |
| `APOSTATE_FOREGROUND` | `0` | `1` = giữ foreground (Docker/systemd) |
| `MOTION_AGENT_ID` | Tự nhận | Đặt tên cố định trên Control Center |
| `APOSTATE_INSTALL_DIR` | Tự dò | Đổi thư mục cài đặt |
