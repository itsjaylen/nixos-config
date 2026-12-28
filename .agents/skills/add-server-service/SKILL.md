---
name: add-server-service
description: >-
  Scaffold and wire a new self-hosted service on SlopOS (bare-metal on `server`
  or stateless workload in K3s/Flux) with port/DB conflict checking, systemd/K8s
  hardening, SOPS secrets, AdGuard DNS, Traefik `.arpa` routing, Homepage, and docs.
  Use when the user asks to add, host, or self-host a new service or app.
---

# Add a Self-Hosted Service to SlopOS

## Step 1: Decide Bare-Metal vs. K3s

- **Bare-Metal NixOS (`hosts/server/services/{data,infra,media,monitoring}/`)**:
  - Stateful databases, large local storage (`/srv/files`, media, games), GPU/hardware access (`/dev/dri`), AirVPN confinement (`vpnConfinement.enable = true`), or bootstrap infra (`adguard`, `gitea`, `netbird`).
- **K3s + Flux (`manifests/apps/<name>.yaml`)**:
  - Stateless web apps, tunnels, dashboards, ingress routing (prefer node affinity `role=small-services`).

## Step 2: Check Existing Allocations First (Mandatory)

Run the port, hostname, Postgres, and Redis conflict checker before choosing any port or DB number:

```bash
bash .agents/skills/add-server-service/scripts/check-ports.sh
```

## Step 3: Scaffold with Security Hardening

### Bare-Metal NixOS Template
Model new services after [filebrowser.nix](../../../../hosts/server/services/data/filebrowser.nix):
- Declare `sops.secrets` targeting `secrets/server/apps.yaml` (or `infra.yaml`/`monitoring.yaml`) with `owner = "root"; mode = "0400";`.
- Render config/env with `sops.templates` and pass into systemd via `LoadCredential` + `restartTriggers`.
- Create a dedicated system user/group (`isSystemUser = true;`).
- Include hardening directives in `serviceConfig`:
  - `ProtectSystem = "strict";`
  - `ProtectHome = true;`
  - `NoNewPrivileges = true;`
  - `PrivateTmp = true;`
  - `StateDirectory` / `CacheDirectory` (avoid broad `ReadWritePaths`)
- If VPN egress is required, set `systemd.services.<name>.vpnConfinement.enable = true;`.
- Open only the required port in `networking.firewall.allowedTCPPorts` (or bind `127.0.0.1` if local-only).

### K3s / Flux Template
Model new workloads after [homepage.yaml](../../../../manifests/apps/homepage.yaml):
- Include pod `securityContext` (`runAsNonRoot: true`, `seccompProfile.type: RuntimeDefault`) and container `securityContext` (`allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`).
- Pin container image tags (avoid `:latest`), define `resources.requests/limits`, and add `readinessProbe` + `livenessProbe`.
- Never commit raw `kind: Secret` objects in `manifests/`.

## Step 4: Complete Wiring Checklist

- [ ] Imported in `hosts/server/services/<domain>/default.nix` (bare-metal) or placed in `manifests/apps/` (K3s)
- [ ] DNS rewrite `<name>.arpa` -> `192.168.50.188` added in `hosts/server/services/infra/adguard.nix`
- [ ] ExternalName Service + Traefik `IngressRoute` added in `manifests/apps/lan-routes.yaml`
- [ ] Dashboard entry added in `manifests/apps/homepage.yaml` (if user-facing)
- [ ] Persistent state added to `hosts/server/services/data/restic.nix` (if stateful)
- [ ] SOPS secret keys documented in `docs/secrets.md` (if new secrets added)
- [ ] Service and port documented in `docs/services.md` (or `docs/k3s.md`)
- [ ] Verified with `bash .agents/skills/nixos-change-verify/scripts/verify.sh server`
