# Secrets & SOPS Rules (`secrets/`)

All files in `secrets/` are encrypted with **SOPS + Age** using rules in `.sops.yaml`.

## Hard Safety Rules

1. **NEVER** modify `secrets/*.yaml` using `write_file`, `edit_file`, `sed`, or direct text editing — SOPS stores a MAC over values and raw edits break decryption or risk writing plaintext.
2. **NEVER** run `sops -d` (or `sops --decrypt`) and print decrypted secret values to stdout/terminal logs.
3. **NEVER** create unencrypted files under `secrets/` (no `.env`, `.key`, `.pem`, or plaintext `.yaml`).
4. **Least-Privilege Scoping** (must match `.sops.yaml`):
   - `secrets/common.yaml`: All 5 hosts (`github_ssh_key`, `gitea_token`, `netbird_setup_key`).
   - `secrets/workstation.yaml`: `desktop`, `laptop` only.
   - `secrets/k3s.yaml`: `server`, `k3s-agent`, `compute` only (`k3s/node-token`).
   - `secrets/server/infra.yaml`: `server` infra only (Garage, Restic, Gitea runner, NetBird, Cloudflare).
   - `secrets/server/monitoring.yaml`: `server` monitoring only (Grafana, Postgres exporter).
   - `secrets/server/apps.yaml`: `server` apps only (SlopUploader, Rustlog, ClickHouse, IngestGo, AIOMetadata, AIOStreams, FileBrowser, Twitch Event Listener, qBittorrent).
5. After modifying recipients in `.sops.yaml`, always run `sops updatekeys <affected-file>` and update `docs/secrets.md`.
