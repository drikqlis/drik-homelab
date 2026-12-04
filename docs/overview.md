# Homelab overview (state 2026-12-05)

What runs where, as found on 2026-12-05. Versions and problems are listed in `docs/modernization-plan.md`.

## Hosts (`ansible/inventory`)
| Group | Hosts | Notes |
|---|---|---|
| baremetal | bm-1, bm-2 | KVM hosts for the VMs below. Arch, kernel 6.12.66-lts, last `pacman -Syu` 2026-01-23 |
| vm | nas-1 (192.168.100.61) | NFS server (pool `hdd1` 54.6 T, 17.2 T used). Exports `/kube-hdd`, media, cloud for the CSI NFS classes. borg + sanoid |
| kube_control | kube-1..3 (192.168.100.81-83) | 4 vCPU / 7 GB, control plane + stacked etcd, NoSchedule taint |
| kube_workers | kube-4 (12 vCPU / 27 GB, taint `workload:PreferNoSchedule`), kube-5 (20 vCPU / 64 GB) | almost every pod runs on kube-5 (69) and kube-4 (18) |
| vps | vps-1 (Hetzner, ssh port 2137) | mailcow (`docs/mailcow.md`); firewall in `opentofu/hetzner` |
| personal / work | mk-x870, mm-b850, mk-z370, ... | desktops/laptops, same `configure.yml` (GUI roles) |

## Kubernetes
- kubeadm 1.34.3 on Arch, containerd 2.2.1, Cilium 1.17.3 (kube-proxy still running), kube-vip: API VIP 192.168.101.10, LoadBalancer range 192.168.101.11-50 via BGP to OPNsense (AS 64501 -> 64500).
- `pacman.conf` on the nodes holds `kubeadm kubelet` (`IgnorePkg`). kubeadm on kube-4/5 is still 1.33.4 (kubelet 1.34.3).
- etcd: kube-1 runs 3.6.5, kube-2/3 run 3.5.21.
- GitOps: Flux 2.4.0, bootstrapped by `opentofu/flux`. `kubernetes/main/bootstrap/{helm-repos,namespaces,kustomizations}` -> one Kustomization per app -> `kubernetes/main/apps/<app>` (HelmRelease + values ConfigMap + OnePasswordItem). Image automation bumps tags for aurutils, dagonite-empire(-dev), jagodanki, wish-journal.
- Own charts: `drikqlis/drik-homelab-helm-charts` (18 charts).

### Load balancer IPs
| IP | Service |
|---|---|
| 192.168.101.11 | ingress-nginx (public apps) |
| 192.168.101.12 | ingress-nginx-internal + authentik LDAP outpost |
| 192.168.101.13 | mumble |

### Storage classes
| Class | Backend | Reclaim | Used by |
|---|---|---|---|
| localpv-nvme (default) | OpenEBS zfs-localpv, ZFS on the node | Delete | 26 PVs on kube-4, 2 on kube-5 (configs, Postgres, Redis) |
| nfs-media | csi-driver-nfs -> nas-1 | Retain | arr stack, jellyfin, qbittorrent (41 Ti share) |
| nfs-cloud | csi-driver-nfs -> nas-1 | Retain | ocis, immich |
| nfs-hdd | csi-driver-nfs -> nas-1 | Delete | aurutils repo, wish-journal content, dagonite scribe |

### Apps (namespace = Helm release)
| App | Host | Ingress | Notes |
|---|---|---|---|
| authentik 2024.12.3 | auth.drik.it | public | SSO for everything; LDAP outpost; Postgres/Redis = frozen `bitnamilegacy` images |
| ocis 7.1.2 | ocis.drik.it | public | chart pinned to last 0.7.x commit (`docs/ocis-auth.md`) |
| immich v1.119.0 | immich.drik.it | public | |
| jellyfin 10.11.2, jellyseerr (preview-OIDC) | jellyfin/jellys.drik.it | public | |
| vaultwarden 1.37.2 | vault.drik.it | public | |
| sonarr, radarr, prowlarr, bazarr + subgen, sabnzbd, qbittorrent | son/rad/prowl/baz/sab/qbit.drik.it | internal | |
| aurutils | aur.drik.it | public | daily AUR build CronJob |
| signal-cli 0.102 | signal.drik.it | internal | `docs/signal-cli.md` |
| mumble | 192.168.101.13 | LB | |
| dagonite-empire (+ -dev) | dagonite-empire(-dev).drik.it | public | image automation, Postgres `postgresql-pgvector:16` |
| jagodanki, wish-journal, solar-creeper | *.drik.it | public | own apps, image tag `latest` or date tags |
| kubernetes-dashboard 2.7.0 + oauth2-proxy | kube.drik.it | internal | dashboard project archived |
| onepassword connect + operator | onepassword.drik.it | internal | syncs 12 `OnePasswordItem` secrets |
| valetudo (ExternalName) | valetudo.drik.it | internal | robot vacuum |
| ragflow | - | - | Kustomization suspended, namespace empty |

## Secrets
| Store | Used by |
|---|---|
| 1Password (Connect + operator in the cluster) | 12 `OnePasswordItem` -> Helm values (`notesPlain`); OpenTofu providers (authentik token, flux) |
| Bitwarden lookups (`community.general.bitwarden`, Vaultwarden at vault.drik.it) | Ansible group_vars (kube-vip, ...) |
| ansible-vault (`ansible/vault_pass`, git-ignored) | `ansible/group_vars/all/users.yml` |
| Local files, git-ignored, synced only via ownCloud | `opentofu/*/terraform.tfstate`, `*.tfvars` |

Bootstrap loop: Vaultwarden, oCIS and 1Password Connect all run in the cluster. Rebuilding the cluster from scratch needs secrets from Vaultwarden/1Password and the tfstate files from ownCloud. Today that works only because local copies exist on the PCs and 1Password is SaaS.

## Backups
- borg (`ansible/roles/borg`): `/etc /home /root /var` from each server, daily 03:00, keep 14 daily / 4 weekly / 1 monthly.
- sanoid ZFS snapshots (`sanoid_enabled: true` by default; 15 min timer).
- `localpv-nvme`: dataset `nvme1/kube-nvme` on kube-4 and kube-5 is snapshotted by sanoid and replicated by syncoid to nas-1 `hdd1/backup` daily (kube-4 00:30, kube-5 23:30; `host_vars/kube-{4,5}.yml`). Postgres copies are crash-consistent snapshots, not dumps.
- Where the borg repos live (off-site or not) is set per host in the vault, not checked.
