# 🔐 Secrets Management (SOPS + Age)

Secrets are encrypted with [`sops-nix`](https://github.com/Mic92/sops-nix) and `age`, split by host/service scope so each machine only receives keys it can decrypt and actually needs.

[⬅️ Back to README](../README.md)

---

## 🗂️ Split Secret Layout

Encryption rules are defined in [`.sops.yaml`](../.sops.yaml):

| File | Age Recipients | Keys | Declared By |
|---|---|---|---|
| `secrets/common.yaml` | Admin + all 5 hosts | `github_ssh_key`, `gitea_token`, `netbird_setup_key` (when `autoLogin = true`) | `modules/nixos/core/sops.nix`, `modules/nixos/services/netbird.nix` |
| `secrets/workstation.yaml` | Admin + `desktop`, `laptop` | `airvpn/*`, `slopuploader_upload_key`, `cloudflare_api_token` | `modules/nixos/desktop/wayland.nix`, `modules/nixos/services/airvpn/`, `modules/nixos/profiles/workstation.nix` |
| `secrets/k3s.yaml` | Admin + `server`, `k3s-agent`, `compute` | `k3s/node-token` | `modules/nixos/services/k3s.nix` |
| `secrets/server/infra.yaml` | Admin + `server` | `cloudflare-env`, `garage_rpc_secret`, `garage_s3_access_key`, `garage_s3_secret_key`, `restic_password`, `gitea_runner_token`, `netbird_auth_secret`, `netbird_store_encryption_key`, `netbird_session_cookie_key` | `garage.nix`, `restic.nix`, `gitea.nix`, `netbird.nix` |
| `secrets/server/monitoring.yaml` | Admin + `server` | `grafana_admin_password`, `grafana_secret_key`, `postgres_exporter_env` | `grafana.nix`, `prometheus.nix` |
| `secrets/server/apps.yaml` | Admin + `server` | `slopuploader/*`, `rustlog/config`, `clickhouse_user_password_sha256`, `ingestgo/*`, `aiometadata/env`, `aiostreams/env`, `filebrowser/admin_password`, `twitch-event-listener/env`, `qbittorrent/password`, `aglaea/env` | `clickhouse.nix`, `filebrowser.nix`, `ingestgo.nix`, `rustlog.nix`, `aiometadata.nix`, `aiostreams.nix`, `twitch-event-listener.nix`, `qbittorrent.nix`, `aglaea.nix`, `scripts/deploy-slopuploader.sh` |

---

## 🔑 Age Key Design

- **`*admin_jaylen`** — Personal age key (`~/.config/sops/age/keys.txt` on `desktop`), included in **every** creation rule so you can edit any secret file locally.
- **`*host_<name>`** — Derived from each machine's `/etc/ssh/ssh_host_ed25519_key` via `ssh-to-age`. Used automatically by `sops-nix` at boot/activation.

---

## ✍️ Everyday Commands

```fish
# Edit a scoped secret file
sops secrets/server/apps.yaml
sops secrets/k3s.yaml

# Derive an age public key from a new host's SSH host key
ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub

# Re-encrypt files after changing recipients in .sops.yaml
sops updatekeys secrets/common.yaml
sops updatekeys secrets/k3s.yaml
```

> ⚠️ **Never commit plaintext secrets.** Always edit through `sops` or encrypt from stdin with `--filename-override`.
