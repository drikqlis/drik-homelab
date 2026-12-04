# Homelab modernization plan (drafted 2026-12-05)

Inventory: `docs/overview.md`. Phases are ordered by dependency; each phase is its own branch + PR. Upstream versions checked 2026-12-05 (GitHub latest release).

## Findings that need attention first

| # | Problem | Evidence | Fix |
|---|---|---|---|
| F1 | **borg backup failing on nas-1** | `borg-backup.service` exit 2 (last run 2026-12-04 03:00); also `zfs-trim@hdd1`, `zfs-trim@nvme1` failed | `sudo journalctl -u borg-backup -n 100` on nas-1 (needs root). All other servers: borg OK |
| F2 | **etcd unstable on kube-1** | in 10 min: ~1400 "apply request took too long", lost leader 15x; `kube-apiserver-kube-1` 93 restarts (liveness fails when local etcd stalls); WAL fsync: 30 % of syncs 8-32 ms (target p99 < 10 ms) | check the VM disk (cache mode, zvol `sync`, NVMe); finish the half-done 1.34 upgrade (below) |
| F3 | **Half-finished 1.34 upgrade** | etcd 3.6.5 on kube-1 vs 3.5.21 on kube-2/3; kubeadm 1.33.4 on kube-4/5 | `kubeadm upgrade node` on kube-2/3 with kubeadm 1.34.3, so all etcd members run the same version |
| F4 | ingress-nginx and kubernetes-dashboard are **archived upstream** (no security fixes) | ingress-nginx last release 1.15.1 (2026-03), dashboard repo archived | phases 5 and 6 |
| F5 | dashboard stack broken | HelmRepository `kubernetes-dashboard` can't fetch; HelmRelease `oauth2-proxy` failed; pod in ImagePullBackOff (`bitnami/kubectl:1.31` is gone from Docker Hub) | replaced in phase 6 |
| F6 | Frozen Bitnami images (no more updates) | `bitnamilegacy/postgresql` 15.4 (authentik), 16.2 (vaultwarden); `bitnamilegacy/redis` (authentik, immich, oauth2-proxy) | phase 7 (CloudNativePG) |
| F7 | aurutils daily sync failing | Sunshine AUR source 404 (`sunshine-2026.1202...pkg.tar.zst`) | drop or pin Sunshine in the package list |
| F8 | Servers not updated for 10.5 months | last `pacman -Syu` 2026-01-22/23; 235-299 pending updates per host | phase 1 |
| F9 | Kubernetes 3 minors behind, Cilium outside its tested range | k8s 1.34.3 vs 1.37.3; Cilium 1.17.3 vs 1.20.5 (check Cilium's k8s compatibility matrix before each step) | phase 2 |
| F10 | No monitoring or alerting found | no Prometheus/VictoriaMetrics/Grafana in the cluster; F1/F2 were silent | phase 9 |

## Phase 0: cleanup (small PRs, no risk)
- Remove dead code/resources: `kubernetes/main/apps/wordpress` (empty dir); `ragflow` (Kustomization suspended, namespace empty); empty namespace `naomictl`; orphan PVC `vaultwarden/data-vaultwardendb-0` (no StatefulSet uses it: check content first).
- Rename typo'd files: `bootstrap/kustomizations/cilium-kustamization.yaml`, `metrics-server-kustomizations.yaml`.
- Confirm which apps are still used (ingress logs only reach back ~3 h, so ask): jagodanki, solar-creeper, dagonite-empire-dev, subgen, mumble, valetudo, signal-cli consumers.
- Probably unused authentik objects: proxy provider `home-forward-auth` (no ingress has forward-auth annotations any more; check the embedded outpost first).
- README: says OpenTofu only bootstraps Flux (it also has `authentik`, `hetzner`).

## Phase 1: OS updates on all servers
Order: bm-1 / bm-2 (VM hosts) need a maintenance window (VMs stop); then nas-1 (all NFS volumes hang while it reboots); kube nodes one at a time.
1. Before the kernel jump (6.12.66-lts -> current LTS): confirm archzfs has a ZFS build for that kernel, or keep the kernel pinned until it does. A kernel without a matching ZFS module = unbootable root on ZFS.
2. Per kube node: `kubectl drain` -> `pacman -Syu` (kubeadm/kubelet stay held by `IgnorePkg`) -> reboot -> `kubectl uncordon`. containerd 2.2.1 -> 2.4.x comes with it.
3. Control-plane nodes one at a time, check `etcdctl endpoint health` between them.
4. Ansible: run `configure.yml --tags upgrade` (role `upgrade`) or do it by hand the first time; record what broke in `docs/runbooks.md`.

## Phase 2: Kubernetes 1.34 -> 1.37
- One minor at a time (kubeadm can't skip): 1.35 -> 1.36 -> 1.37. Arch `extra` only ships the newest, so take `kubeadm`/`kubelet` 1.35.x and 1.36.x from the Arch Linux Archive (`archive.archlinux.org/packages/k/kubeadm/`), keep `IgnorePkg`.
- Before each step: deprecated API check (`kubent` or `pluto`), Cilium compatibility.
- **Cilium first**: 1.17 -> 1.18 -> 1.19 -> 1.20, one minor per step (Cilium's upgrade guide), with the pre-flight check. Then consider kube-proxy replacement (Cilium already runs; removes kube-proxy DaemonSet).
- etcd ends on 3.6.x everywhere (kubeadm manages it).
- Update the `kubernetes` Ansible role so a fresh node joins at the new version.

## Phase 3: secrets (replace 1Password)
Today: 1Password (k8s operator + OpenTofu), Bitwarden lookups to Vaultwarden (Ansible), ansible-vault (users.yml).
Plan:
1. Install **External Secrets Operator (ESO)** and convert the 12 `OnePasswordItem` to `ExternalSecret` with the 1Password provider first. Apps stop depending on the backend.
2. Stand up the new backend and switch the ESO `ClusterSecretStore`; move OpenTofu providers and Ansible lookups to it.
3. Remove 1Password Connect + operator, cancel the subscription.

Backend options (decision D1):
- **OpenBao** (open-source fork of Vault, same API and Terraform/Ansible tooling; HashiCorp Vault itself is BSL, free for this use but not open source). Kubernetes auth for ESO, KV v2.
- Vaultwarden via ESO webhook + `bw serve`: no new service (Ansible already uses it), but no Kubernetes auth and a long-lived token.

Bootstrap loop (chicken-and-egg): anything in the cluster can't be what you need to rebuild the cluster. Options:
- Run OpenBao on nas-1 (or a small VM) outside Kubernetes: available when the cluster is down; Ansible/OpenTofu use it before the cluster exists. Recommended.
- Run it in the cluster and accept a manual bootstrap: unseal keys + root token + age key in Vaultwarden **and** on paper; restore order documented in `docs/runbooks.md`.
- Either way: auto-unseal is not free (needs a KMS or a transit Bao); with a manual unseal, every nas-1 reboot needs `bao operator unseal` (3 of 5 keys).

## Phase 4: Flux -> Argo CD
- Argo CD 3.6, app-of-apps or ApplicationSet over `kubernetes/main/apps/*`; Helm charts via multi-source Applications (chart repo + values from git).
- Image automation (aurutils, dagonite-empire(-dev), jagodanki, wish-journal) -> Argo CD Image Updater (git write-back).
- Migrate app by app: suspend the Flux Kustomization + HelmRelease, create the Argo Application with the same release name and namespace; Argo adopts the resources. Remove the Helm release secrets afterwards (Argo renders with `helm template`; `helm list` stops being the source of truth).
- **Gotcha: charts using Helm `lookup`**. Argo can't run `lookup`, so values the chart generates once and keeps via `lookup` would be regenerated on every sync. The oCIS chart does this for all its secrets and IDs (`storage-uuid`, JWT secrets, service account IDs): a new `storage-uuid` = oCIS loses its storage. Before moving oCIS: copy the live Secrets/ConfigMaps into ESO-managed secrets and set the chart's `secretRefs`/`configRefs`. Check every chart for `lookup` (`grep -r lookup charts/*/templates`).
- Remove Flux and `opentofu/flux` at the end; bootstrap Argo CD with OpenTofu (helm provider) or a one-shot `helm install`.

## Phase 5: ingress-nginx -> Gateway API
- Recommended: **Cilium Gateway API** (Cilium is already the CNI, Envoy built in, no new component). Alternatives: Envoy Gateway 1.10, Traefik 3.8, NGINX Gateway Fabric 2.9.
- Two Gateways like today: public (192.168.101.11) and internal (192.168.101.12, shared with the LDAP outpost).
- Little to translate: `proxy-body-size` on 6 ingresses (Envoy has no default limit), timeouts on 2 (HTTPRoute `timeouts`), websocket on 1 (native), `configuration-snippet` on valetudo (rewrite as an HTTPRoute filter).
- cert-manager issues for Gateways (`--enable-gateway-api`; Gateway listener certs instead of Ingress annotations).
- Run both side by side on new IPs, move app by app, swap the IPs last. Hairpin note: oCIS calls `https://ocis.drik.it/data/...` from inside the cluster, so test uploads after the switch.

## Phase 6: dashboard
- Recommended: **Headlamp** (kubernetes-sigs, OIDC straight to authentik, no oauth2-proxy). Removes kubernetes-dashboard, oauth2-proxy and its Redis.
- kube-apiserver OIDC via authentik (`kube-apiserver-provider`) stays for kubectl.

## Phase 7: app updates
Shared groundwork: **CloudNativePG** for all Postgres (authentik, vaultwarden, immich, dagonite x2): replaces the frozen Bitnami images and gives real backups (WAL + base backups to S3, e.g. a MinIO bucket on nas-1). Move each DB with `pg_dump`/restore.

| App | Now | Latest | Notes |
|---|---|---|---|
| authentik | 2024.12.3 | 2026.11.0 | many releases: follow the upgrade notes for each; Redis no longer needed in new versions; new Postgres via CNPG |
| immich | v1.119.0 | v3.4.2 | big jump (v2 stable, DB extension change to VectorChord): follow migration notes, back up first |
| oCIS | 7.1.2 (chart 0.7.x pin) | 8.2.4 (chart 0.8.0) | `showUserEmail` -> `displayedAttributes`; move the chart pin + image together |
| jellyfin | 10.11.2 | 12.4 | check plugin (SSO) compatibility first |
| jellyseerr preview-OIDC | - | seerr v3.5.2 | project renamed to Seerr, OIDC now built in |
| vaultwarden | 1.37.2 | 1.37.5 | patch |
| cert-manager | 1.17.4 | 1.21.3 | read each minor's notes |
| csi-driver-nfs | 4.10.0 | 4.13.6 | |
| zfs-localpv | 2.7.1 | 2.11.2 | |
| metrics-server | 0.6.4 | 0.9.1 | |
| arr stack, qbittorrent, sabnzbd, mumble, signal-cli, own charts | see `drik-homelab-helm-charts` audit 2026-12-02 (in LLM-Notes `homelab-helm-charts.md`) | | pin `latest` tags |

## Phase 8: everything as code
- **authentik fully in OpenTofu**: provider `goauthentik/authentik` 2026.8.x (match the server version), `import {}` blocks + `tofu plan -generate-config-out=` for providers, applications, flows/stages, outposts, property mappings. Settings changed by hand are listed in `docs/ocis-auth.md`.
- **Remote state**: today `terraform.tfstate` + `*.tfvars` exist only as git-ignored files in the ownCloud folder (and oCIS runs in the cluster). Move to an S3 backend (MinIO on nas-1) or the `pg` backend, with OpenTofu state encryption.
- More candidates: Cloudflare DNS records (cert-manager already uses a CF token), libvirt VMs on bm-1/bm-2 (README goal), GitHub repos/deploy keys, OPNsense (BGP peers) if a provider fits.

## Phase 9: keep it from going stale again
- **Renovate** on drik-homelab and drik-homelab-helm-charts: PRs for chart versions, image tags, Argo CD/Gateway CRDs. Replace `latest` tags with versioned ones so updates are visible.
- **Monitoring + alerting**: VictoriaMetrics or kube-prometheus-stack + Grafana; alerts to Signal (signal-cli already runs). First alerts: failed systemd units (would have caught F1), etcd fsync/leader changes (F2), Flux/Argo sync failures (the oCIS HelmRelease failed silently for months, ~8400 attempts), certificate expiry, backup age, Signal bot account health.
- `docs/runbooks.md`: node upgrade, k8s minor upgrade, restore a PVC from syncoid, restore Postgres, rebuild the cluster from zero (bootstrap order).

## Decisions
- D1 secrets backend: OpenBao on nas-1 (recommended) / OpenBao in the cluster / Vaultwarden via ESO webhook / HashiCorp Vault
- D2 ingress: Cilium Gateway API (recommended) / Envoy Gateway / Traefik
- D3 dashboard: Headlamp (recommended) / none (k9s locally)
- D4 Postgres: CloudNativePG for all (recommended) / keep per-chart databases
- D5 apps to remove: see phase 0 list
- D6 order of phase 4 (Argo CD) vs 2 (k8s upgrade): k8s first (recommended; Argo then starts on a current cluster)
