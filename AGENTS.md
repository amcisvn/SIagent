# SIagent — Repository Reference

## Layout

- `scripts/deploy.sh`, `scripts/bootstrap-linux.sh`: Linux x86_64 installer and service runner (`--ensure`, `--update`, `--verify`, `--stop`).
- `scripts/deploy.ps1`, `scripts/bootstrap-windows.ps1`: Windows x64 installer and service runner (`-Verify`, `-Update`, `-Stop`).
- `scripts/verify.py`: Local HTTP health and frame check script.
- `version.json`: Current release metadata and SHA-256 checksums.
- `docs/LINUX.md`: Linux download, extract, and startup commands.
- `docs/WINDOWS.md`: Windows download, extract, and startup commands.

## Mirrors

- Primary (`lab.mc.is`): `https://lab.mc.is/assets/`
  - Manifest: `https://lab.mc.is/assets/apostate-version.json`
  - Linux bundle: `https://lab.mc.is/assets/apostate-linux-agent-x64.tar.zst` (or `.tar.gz`)
  - Linux binary: `https://lab.mc.is/assets/apostate-agent-linux-x64`
  - Windows bundle: `https://lab.mc.is/assets/apostate-windows-agent-x64.zip`
- Secondary (HuggingFace): `https://huggingface.co/datasets/mmocenter123/desktop-relay-binaries/resolve/main/apostate/`
  - Manifest: `.../apostate/version.json`
  - Linux bundle: `.../apostate/apostate-linux-agent-x64.tar.zst` (or `.tar.gz`)
  - Linux binary: `.../apostate/apostate-agent-linux-x64?download=true`
  - Windows bundle: `.../apostate/apostate-windows-agent-x64.zip`

## Verification

```bash
# Linux
curl -sS http://127.0.0.1:18990/api/health
python3 scripts/verify.py

# Windows
python scripts/verify.py 18980
```
