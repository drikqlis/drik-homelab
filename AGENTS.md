# drik-homelab

Homelab infra: `ansible/` (hosts and roles, servers and PCs), `kubernetes/` (Flux GitOps), `opentofu/` (flux bootstrap, authentik users/groups, hetzner firewall), `scripts/`. Own Helm charts: `drikqlis/drik-homelab-helm-charts`.

## Rules
- Bigger changes: branch + PR, never straight to `main` (Flux deploys `main`).
- Server changes only through ansible (roles/host_vars), cluster through `kubernetes/` (Flux), cloud/authentik through `opentofu/`. One-off manual operations get written down.
- Secrets never in git: 1Password/OnePasswordItem, Bitwarden lookups (Ansible), ansible-vault. tfstate/tfvars are git-ignored and live only in the ownCloud folder.

## Docs
- `docs/overview.md`: inventory: hosts, cluster, apps, storage, LB IPs, secrets, backups (state 2026-12-05).
- `docs/modernization-plan.md`: findings + phased upgrade plan (OS, k8s, secrets, Argo CD, Gateway API, apps, IaC, monitoring) and open decisions.
- `docs/ocis-auth.md`: oCIS/authentik login settings (what lives in the authentik DB), oCIS chart pin.
- `docs/jellyfin.md`: Authentik password reset steps.
- `docs/mailcow.md`: mailcow on vps-1: host nginx/TLS setup, update procedure, rollback, known issues.
- `docs/zfs-snapshots.md`: sanoid/syncoid PVC snapshots and replication to nas-1, space handling (refquota, reserved dataset), re-seed and restore (added in PR #7).
- `docs/signal-cli.md`: signal-cli REST API: numbers, consumers, version limits.
