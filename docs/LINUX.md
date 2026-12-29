# Hướng Dẫn Triển Khai Apostate Agent Trên Linux (`SIagent`)

Tài liệu chi tiết cho tất cả máy Linux x86_64: **Codex**, **Muse AI VM**, **CloudRun Dev/Pre (gVisor)**, **Google Colab (L4/T4)**, **Kaggle (2xT4/CPU)** và **VPS Ubuntu/Debian trắng**.

---

## 1. Yêu Cầu Quyền `root` & Lệnh Triển Khai (Có Dự Phòng `lab.mc.is`)

> **Bắt buộc chạy bằng quyền `root` (`uid=0`) hoặc `root` trong container** (`docker exec -u 0`, Colab/Kaggle/CloudRun `root`, hoặc `sudo -E` trên Muse/Codex/VPS). Chạy bằng `root` đảm bảo binary đọc đủ `/proc/<pid>/fd` để dọn sạch toàn bộ stack cũ, truy cập socket Tailscale `/var/run/tailscale/tailscaled.sock` và quản lý cổng/watchdog không lỗi phân quyền. `deploy.sh` và `bootstrap-linux.sh` tự gọi `sudo -n -E` nâng quyền nếu khả dụng.

### Mặc định (tự thử HuggingFace -> tự fallback sang `https://lab.mc.is/assets` -> `https://mc.is/assets`)
```bash
git clone --depth 1 https://github.com/amcisvn/SIagent.git /tmp/SIagent && ([ "$(id -u)" -eq 0 ] && bash /tmp/SIagent/scripts/deploy.sh || sudo -E bash /tmp/SIagent/scripts/deploy.sh)
```

### Luồng dự phòng trực tiếp qua `lab.mc.is` (dành cho Codex hoặc mạng chặn `huggingface.co`)
```bash
# Nếu có git:
git clone --depth 1 https://github.com/amcisvn/SIagent.git /tmp/SIagent && ([ "$(id -u)" -eq 0 ] && APOSTATE_MIRROR=lab bash /tmp/SIagent/scripts/deploy.sh || sudo -E APOSTATE_MIRROR=lab bash /tmp/SIagent/scripts/deploy.sh)

# Hoặc 1 dòng trực tiếp từ lab.mc.is (không cần git, không cần huggingface.co, không cần github.com):
curl -fsSL "https://lab.mc.is/assets/bootstrap-linux-cloud.sh" | ([ "$(id -u)" -eq 0 ] && APOSTATE_MIRROR=lab bash || sudo -E APOSTATE_MIRROR=lab bash)
```

### Đường dẫn tải dự phòng trực tiếp trên `lab.mc.is`
- Linux x64 (có `zstd`, 182 MB): `https://lab.mc.is/assets/apostate-linux-agent-x64.tar.zst`
- Linux x64 (không `zstd` / gVisor, 188 MB): `https://lab.mc.is/assets/apostate-linux-agent-x64.tar.gz`
- Script bootstrap Linux: `https://lab.mc.is/assets/bootstrap-linux-cloud.sh`
- Tài liệu hướng dẫn `.md`: `https://lab.mc.is/assets/MUSE_AI_APOSTATE_MIGRATION_GUIDE.md`

---

## 2. An Toàn Đĩa `/tmp` Nhỏ (Muse VM `tmpfs` 512 MB)

Bản script đã sửa triệt để lỗi `No space left on device` trên các máy VM có `/tmp` giới hạn `tmpfs` 512 MB:
- Thư mục staging tải file nén và giải nén (`STAGE_BASE`) tự động đặt **cạnh `INSTALL_DIR` trên đĩa lớn bền vững** (cùng filesystem nên `mv` là rename nguyên tử).
- Biến `TMPDIR` chỉ được dùng khi thư mục ghi được và `df -Pk` báo trống **>= 1 GiB** (`1048576` KiB).
- Tự dọn file tạm qua `trap EXIT` nếu tải hoặc giải nén lỗi.

---

## 3. Sống Sót Qua VM Replace Trên Muse AI (Hook `--ensure` + Tắt Cron/Hook Cũ)

Trên Muse VM, khi máy bị replace:
- Toàn bộ process đang chạy bị dừng và `/tmp` bị xóa sạch, nhưng thư mục cài đặt trong workspace (`/home/hatch/workspace/apostate-linux-agent-x64`) còn nguyên.
- Script đã chuyển toàn bộ trạng thái watchdog tầng 1 và ảnh verify tạm ra khỏi `/tmp` vào thư mục anh em **`$(dirname "$INSTALL_DIR")/.apostate-runtime/`** (sống qua cả VM replace lẫn `--update`):
  - `~/workspace/.apostate-runtime/watchdog-runner.sh`
  - `~/workspace/.apostate-runtime/watchdog.pid`
  - `~/workspace/.apostate-runtime/apostate-agent.log`
  - `~/workspace/.apostate-runtime/bootstrap-linux.sh` (bản tự lưu bền vững)

### Cấu hình bắt buộc trên Muse AI VM sau khi cài xong
1. **Tắt toàn bộ hook/cron cũ của stack trước đây:**
   - Tắt các hook watchdog cũ của Chrome CDP, Xvnc/noVNC, `muse_agent.py`, `desktop_bridge.py`.
   - Tắt cron dọn cache Chrome cũ (`chrome-cache-daily`) vì Chrome cũ không còn chạy và module `websocket` bị mất sau VM replace.
2. **Thêm 1 hook giám sát bền vững duy nhất** (chạy bằng quyền `root` / `sudo -E`, do runtime Muse quản lý hoặc crontab root `--install-cron`) chạy định kỳ 1–2 phút:
   ```bash
   sudo -E bash /home/hatch/workspace/.apostate-runtime/bootstrap-linux.sh --ensure
   ```
   - Nếu Apostate đang khỏe (`browser_healthy:true`): thoát ngay mã `0` trong <0,5 giây.
   - Nếu vừa bị VM replace: tự dựng lại ngay từ binary có sẵn trong workspace (không tải lại mạng) và lên `STATUS=READY` trong ~3–10 giây.

---

## 4. Tự Đóng Hệ Thống Cũ (`APOSTATE_RECLAIM_LEGACY=1`)

Binary `apostate` tích hợp sẵn `reclaimLegacyLinuxServices()` bằng Go thuần (`/proc` và `/proc/net/tcp{,6}`):
- **Tự đóng:** `chrome`, `google-chrome`, `chromium`, `opera`, `firefox`, `msedge`, `brave`, `Xvfb`, `Xvnc`, `Xtigervnc`, `x11vnc`, `websockify`, `xfce4-*`, `fluxbox`, `openbox`, `aaio_socks5_daemon.cjs`, `codex_socks_tunnel.py`, `http_worker.py`, `muse_agent.py`, `agent_watchdog.py`, `desktop_bridge.py`, bản `apostate`/`apostate-browser` cũ.
- **Bảo vệ tuyệt đối:** `nginx`, `control-plane-api`, `cloud_sql_proxy`, `server.ts`, `datalab`, `jupyter-server`, `kernel_manager_proxy`, `sshd`, `tailscaled`, `cloudflared`, `systemd`, `docker-init` và chuỗi tiến trình cha của shell hiện tại.

---

## 5. Biến Môi Trường Tùy Chọn

| Biến | Mặc định | Ý nghĩa |
|---|---|---|
| `APOSTATE_MIRROR` | `auto` | `auto` (HF -> `lab.mc.is` -> `mc.is`), `lab` (đi thẳng `lab.mc.is` cho Codex/chặn HF) |
| `APOSTATE_REQUIRE_ROOT` | `0` | Tự nâng quyền `sudo -n -E` khi có; đặt `1` để bắt buộc `uid=0` và dừng lỗi nếu không có quyền `root` |
| `APOSTATE_NO_SUDO` | `0` | `1` = tắt tự động nâng quyền `sudo -n -E` |
| `APOSTATE_FORCE_UPDATE` | `0` | `1` = xóa bản cũ và tải lại gói mới nhất |
| `APOSTATE_RECLAIM_LEGACY` | `1` | `1` = tự dọn dịch vụ cũ; `0` = tắt |
| `PORT` | Tự động (`8080`/`18990`) | Chỉ định cổng HTTP |
| `APOSTATE_TS_MODE` | `auto` | `auto`, `embed`, `off` |
| `APOSTATE_TS_AUTHKEY` | Nhúng sẵn | Ghi đè khóa Tailscale mới (`tskey-auth-...`) |
| `AAIO_ZERO_GPU_MODE` | Tự dò `nvidia-smi` | `1` = SwiftShader (0 MiB VRAM), `0` = GPU thật |
| `APOSTATE_WATCHDOG` | `1` | `1` = bật watchdog tầng 1; `0` = chạy trực tiếp |
| `APOSTATE_INSTALL_CRON` | `0` | `1` = tự cài cron `@reboot` + `*/2` gọi `--ensure` |
| `APOSTATE_FOREGROUND` | `0` | `1` = giữ foreground (Docker/systemd) |
| `MOTION_AGENT_ID` | Tự nhận | Đặt tên cố định trên Control Center |
| `APOSTATE_INSTALL_DIR` | Tự dò | Đổi thư mục cài đặt |
