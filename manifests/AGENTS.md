# K3s & Flux GitOps Rules (`manifests/`)

Everything under `manifests/` is continuously reconciled onto the 3-node K3s cluster (`server`, `compute`, `k3s-agent`) by **Flux CD** watching `main` on local Gitea. **Pushing to `main` deploys directly to the cluster.**

## Security & Workload Standards

- **Never commit raw Kubernetes `Secret` manifests** containing plaintext or base64-encoded credentials. Sync K8s secrets out-of-band from SOPS (see `scripts/deploy-slopuploader.sh`) or external/sealed secret patterns.
- **Pod & Container SecurityContext** (required for all new Deployments/DaemonSets/Jobs):
  - Pod: `runAsNonRoot: true`, `seccompProfile: { type: RuntimeDefault }`, explicit `runAsUser`/`runAsGroup`/`fsGroup`.
  - Container: `allowPrivilegeEscalation: false`, `capabilities: { drop: ["ALL"] }`, `readOnlyRootFilesystem: true` where possible.
- **Image Pinning**: Prefer pinned semver tags or digests over `:latest` for reproducible rollbacks.
- **Resources & Probes**: Always specify `resources.requests`, `resources.limits`, `readinessProbe`, and `livenessProbe`.
- **Scheduling**: Prefer `role=small-services` node affinity for lightweight stateless apps so `server` stays focused on stateful workloads and control-plane duties.
- **RBAC**: Strictly least-privilege (`get`/`list` only on specific resources); never grant `*` verbs or `cluster-admin` unless strictly justified.
- **LAN Routes (`manifests/apps/lan-routes.yaml`)**: Match every new `<name>.arpa` IngressRoute with a DNS rewrite in `hosts/server/services/infra/adguard.nix`.
- **Flux System (`manifests/flux-system/`)**: Avoid hand-editing `gotk-components.yaml`; manage via Flux CLI / documented manifests.
