---
name: sops-secrets-ops
description: >-
  Manage least-privilege SOPS + Age secrets, add new secret keys or host recipients,
  wire sops-nix templates with systemd LoadCredential, and sync K8s secrets safely.
  Use when adding, rotating, scoping, or debugging secrets in SlopOS.
---

# SOPS & Age Secret Operations

## Golden Rules

- **NEVER** edit `secrets/*.yaml` directly with text tools — always use `sops <file>`.
- **NEVER** print decrypted values (`sops -d`) into terminal output or chat context.
- **NEVER** interpolate secret files into `/nix/store` (e.g., via `builtins.readFile`).

## Choosing the Right Secret File (`.sops.yaml`)

Pick the narrowest scope possible:

| Scope | File | Recipients |
|---|---|---|
| Shared across every host | `secrets/common.yaml` | Admin + all 5 hosts |
| Desktop & Laptop only | `secrets/workstation.yaml` | Admin + `desktop`, `laptop` |
| K3s cluster nodes | `secrets/k3s.yaml` | Admin + `server`, `k3s-agent`, `compute` |
| Server infra (Garage, Restic, NetBird, Gitea runner, Cloudflare) | `secrets/server/infra.yaml` | Admin + `server` |
| Server monitoring (Grafana, Postgres exporter) | `secrets/server/monitoring.yaml` | Admin + `server` |
| Server apps (web/media/DB app creds) | `secrets/server/apps.yaml` | Admin + `server` |

## Wiring Secrets in NixOS Modules

Prefer `sops.templates` + systemd `LoadCredential` so secrets stay `0400 root:root` and are only injected into the service's private `CREDENTIALS_DIRECTORY`:

```nix
sops.secrets."myservice/api_key" = {
  sopsFile = ../../../../secrets/server/apps.yaml;
  owner = "root";
  mode = "0400";
};

sops.templates."myservice.env" = {
  owner = "root";
  mode = "0400";
  content = ''
    API_KEY=${config.sops.placeholder."myservice/api_key"}
  '';
};

systemd.services.myservice = {
  restartTriggers = [ config.sops.templates."myservice.env".path ];
  serviceConfig.LoadCredential = "env:${config.sops.templates."myservice.env".path}";
};
```

## Common Maintenance Commands (Run by User)

- **Edit a secret file**: `sops secrets/server/apps.yaml`
- **Derive a new host's Age public key**: `ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub`
- **Re-encrypt after editing `.sops.yaml`**:
  ```bash
  sops updatekeys secrets/common.yaml
  sops updatekeys secrets/k3s.yaml
  ```
- **Sync SlopUploader K8s secrets**: `sudo ./scripts/deploy-slopuploader.sh`
- **Verify all secret files remain encrypted**: `bash .agents/skills/security-audit/scripts/scan.sh`
