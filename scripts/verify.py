#!/usr/bin/env python3
"""
SIagent Cross-Platform Live Verifier (Linux & Windows, zero external dependencies).
Checks /api/health, /aaio/v1/health (caps 0177/0178), /frame.jpg (JPEG magic ffd8ff),
and POST /input (trusted:true).
"""
from __future__ import annotations

import json
import os
import platform
import sys
import urllib.request


def http_get(url: str, timeout: float = 5.0) -> bytes:
    with urllib.request.urlopen(url, timeout=timeout) as resp:
        if resp.status != 200:
            raise RuntimeError(f"HTTP {resp.status}")
        return resp.read()


def http_post_json(url: str, payload: dict, timeout: float = 5.0) -> dict:
    req = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


def detect_port(explicit_port: int | None) -> int | None:
    cands = []
    if explicit_port:
        cands.append(explicit_port)
    env_p = os.environ.get("PORT", "").strip()
    if env_p.isdigit():
        cands.append(int(env_p))
    cands.extend([18990, 18980, 8080])
    seen = set()
    for p in cands:
        if p in seen:
            continue
        seen.add(p)
        try:
            data = json.loads(http_get(f"http://127.0.0.1:{p}/api/health", timeout=2.5).decode("utf-8", "replace"))
            if isinstance(data, dict) and "browser_healthy" in data:
                return p
        except Exception:
            continue
    return None


def main() -> int:
    explicit = int(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1].isdigit() else None
    port = detect_port(explicit)
    if not port:
        print("[siagent-verify] FAIL: Apostate HTTP API not reachable on 18990/18980/8080")
        return 1

    health = json.loads(http_get(f"http://127.0.0.1:{port}/api/health").decode("utf-8", "replace"))
    aaio = json.loads(http_get(f"http://127.0.0.1:{port}/aaio/v1/health").decode("utf-8", "replace"))
    jpg = http_get(f"http://127.0.0.1:{port}/frame.jpg", timeout=8.0)
    inp = http_post_json(f"http://127.0.0.1:{port}/input", {"action": "mouse_move", "x": 200, "y": 200})

    caps = aaio.get("capabilities") or aaio.get("caps") or []
    caps_str = json.dumps(caps)
    has_0178 = "0178-" in caps_str
    has_0177 = "0177-" in caps_str
    is_linux = platform.system().lower() == "linux"
    caps_ok = (has_0177 and has_0178) if is_linux else has_0178
    jpg_ok = len(jpg) > 5000 and jpg[:3] == b"\xff\xd8\xff"
    inp_ok = bool(inp.get("ok"))

    print(f"[siagent-verify] OS={platform.system()} PORT={port} VERSION={health.get('version')}")
    print(f"[siagent-verify] BROWSER_HEALTHY={health.get('browser_healthy')} DESKTOP_READY={health.get('desktop_ready')} SOCKS5={health.get('socks5_ready')}")
    print(f"[siagent-verify] TAILSCALE_ONLINE={health.get('tailscale_online')} IP={health.get('tailscale_ip') or 'local'}")
    print(f"[siagent-verify] CAPS_OK={caps_ok} (0177={has_0177}, 0178={has_0178})")
    print(f"[siagent-verify] FRAME_JPG={len(jpg)}B magic={jpg[:3].hex()} ok={jpg_ok}")
    print(f"[siagent-verify] INPUT={json.dumps(inp)}")

    if health.get("browser_healthy") and caps_ok and jpg_ok and inp_ok:
        print("[siagent-verify] STATUS=READY")
        return 0
    print("[siagent-verify] STATUS=DEGRADED")
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
