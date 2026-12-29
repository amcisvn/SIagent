# SIagent — Apostate AI Browser & Agent Auto-Deploy (Linux & Windows)

Kho Git triển khai tự động **Apostate Agent (`v2026.12.29.3`, Chromium `155.0.8059.31` + AAIO `0177`/`0178`)** trên cả **Linux x86_64** và **Windows x64**.

Bất kỳ AI Agent nào (Codex, Muse AI, Claude, Antigravity, Gemini CLI) hoặc người vận hành chỉ cần đọc file `README.md` / `AGENTS.md` này, tải kho `SIagent` về và chạy đúng 1 lệnh theo hệ điều hành là tự động:
1. Tải gói binary chuẩn từ HuggingFace (`mmocenter123/desktop-relay-binaries/apostate/`).
2. Tự dọn dịch vụ trùng lặp cũ (Linux: tự đóng Chrome/Opera/Xvfb/x11vnc/websockify/XFCE/proxy cũ mà vẫn bảo vệ tuyệt đối `nginx`, `server.ts`, `datalab`, `sshd`, `tailscaled`, `cloudflared`).
3. Tự nhận cấu hình phần cứng GPU/CPU (`AAIO_ZERO_GPU_MODE=0` nếu có GPU thật, `1` nếu không GPU).
4. Khởi chạy **Watchdog tự khôi phục 2 tầng** (tầng 1 supervisor tự khởi động lại `apostate`, tầng 2 giữ `apostate-browser`).
5. Tự kết nối **Tailscale Mesh (`APOSTATE_TS_MODE=auto`)** + **MCP / Desktop Relay** để hiện card **LIVE** trên Control Center (`Desktop Grid`).
6. Tự chạy kiểm chứng đầu cuối (`/api/health`, `/aaio/v1/health`, `/frame.jpg`, `POST /input`) và in `STATUS=READY`.

---

## 1. Triển Khai Nhanh Trên Linux (Codex, Muse VM, CloudRun, Colab, Kaggle, VPS)

### Cách 1 — Clone kho Git `SIagent` và chạy (khuyến nghị cho AI Agent)
```bash
git clone --depth 1 https://github.com/amcisvn/SIagent.git /tmp/SIagent && bash /tmp/SIagent/scripts/deploy.sh
```

### Cách 2 — Chạy trực tiếp 1 dòng không cần `git`
```bash
curl -fsSL "https://raw.githubusercontent.com/amcisvn/SIagent/main/scripts/bootstrap-linux.sh" | bash
```

### Lệnh quản trị Linux
```bash
# Kiểm tra & verify hệ thống đang chạy
bash /tmp/SIagent/scripts/deploy.sh --verify

# Ép tải lại bản mới nhất & khởi động lại
bash /tmp/SIagent/scripts/deploy.sh --update

# Chạy foreground (Docker PID 1 / systemd / tmux)
bash /tmp/SIagent/scripts/deploy.sh --foreground

# Dừng toàn bộ watchdog + apostate + apostate-browser
bash /tmp/SIagent/scripts/deploy.sh --stop
```

Chi tiết đầy đủ về cơ chế tự đóng dịch vụ cũ, bảng tương thích từng môi trường và biến môi trường Linux: xem [docs/LINUX.md](docs/LINUX.md).

---

## 2. Triển Khai Nhanh Trên Windows x64 (Workstation, VPS, VM)

### Cách 1 — Clone kho Git `SIagent` và chạy (PowerShell)
```powershell
git clone --depth 1 https://github.com/amcisvn/SIagent.git "$env:TEMP\SIagent"; powershell -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\SIagent\scripts\deploy.ps1"
```

### Cách 2 — Chạy trực tiếp 1 dòng không cần `git` (PowerShell)
```powershell
irm "https://raw.githubusercontent.com/amcisvn/SIagent/main/scripts/deploy.ps1" | iex
```

### Cách 3 — Chạy qua CMD sau khi clone
```cmd
scripts\deploy.cmd
```

### Lệnh quản trị Windows
```powershell
# Kiểm tra & verify hệ thống đang chạy
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\deploy.ps1 -Verify

# Ép cập nhật bản Windows mới nhất
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\deploy.ps1 -Update

# Đăng ký tự chạy cùng Windows (Scheduled Task ONLOGON) + khởi chạy ngay
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\deploy.ps1 -InstallTask

# Dừng watchdog + apostate.exe + trình duyệt quản lý bởi SIagent
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\deploy.ps1 -Stop
```

Chi tiết cổng mặc định (`:18980`, VNC `:15901`, noVNC `:16080`, SOCKS5 `:11085`) để không đụng dịch vụ production cục bộ: xem [docs/WINDOWS.md](docs/WINDOWS.md).

---

## 3. Kiểm Chứng Đa Nền Tảng (Linux & Windows)

```bash
python3 scripts/verify.py
```
(Hoặc `python scripts\verify.py` trên Windows.)

Tiêu chí đạt chuẩn (`STATUS=READY`):
- `BROWSER_HEALTHY=True`, `DESKTOP_READY=True`
- `CAPS_OK=True` (`0177` + `0178` trên Linux; `0178` trên Windows)
- `FRAME_JPG` > 5000 bytes, magic header `ffd8ff` (JPEG hợp lệ)
- `INPUT` trả `{"ok": true, ...}`

---

## 4. Gói Binary Chính Thức (`manifest.json`)

Kho Git chỉ chứa script nhẹ và tài liệu (<100 KB) để `git clone` tức thì. Các gói binary nặng được tự động tải từ HuggingFace CDN công khai (`mmocenter123/desktop-relay-binaries/apostate/`):

| Nền tảng | File | Kích thước | SHA-256 |
|---|---|---:|---|
| Linux x64 (có `zstd`) | `apostate-linux-agent-x64.tar.zst` | 182.0 MB | `100f77eb0418e7ecd8803924160c987e4ec71a8bd31938752e5754bb934ab856` |
| Linux x64 (không `zstd` / gVisor) | `apostate-linux-agent-x64.tar.gz` | 188.0 MB | `ff9224919a1741417fe7ca08b1c665354a3acd423b630db06e7c0e697c1183a2` |
| Windows x64 (`apostate.exe` + Chromium 155) | `apostate-windows-agent-x64.zip` | 211.3 MB | `fb41ce28a665d6ca74e2bc539d9f00f35068c1af1ec96cf928c622c44a49fce2` |

---

## 5. Cấu Trúc Thư Mục

```text
SIagent/
├── README.md                 # Hướng dẫn chính cho người dùng & AI Agent
├── AGENTS.md                 # Giao thức thực thi tự động dành riêng cho AI Agent
├── manifest.json             # Danh sách URL + SHA-256 + cổng chuẩn Linux/Windows
├── scripts/
│   ├── deploy.sh             # Entrypoint Linux (gọi bootstrap-linux.sh)
│   ├── bootstrap-linux.sh    # Bộ cài + tự dọn legacy + watchdog 2 tầng Linux
│   ├── deploy.ps1            # Bộ cài + watchdog 2 tầng + verify Windows
│   ├── deploy.cmd            # Wrapper CMD 1-click Windows
│   └── verify.py             # Công cụ verify đa nền tảng (Python stdlib)
└── docs/
    ├── LINUX.md              # Chi tiết triển khai & bảng auto-reclaim Linux
    └── WINDOWS.md            # Chi tiết triển khai & tách cổng an toàn Windows
```
