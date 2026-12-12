# Woodpecker CI (ci.drik.it)

CI for the repos on [Forgejo](forgejo.md). Internal Gateway only.

## Where
- App `kubernetes/apps/woodpecker`: chart `woodpecker` from https://woodpecker-ci.org/. Server (StatefulSet, SQLite on a 5 GiB `localpv-nvme` volume: users, repos, pipeline history, logs) and one agent (Kubernetes backend).
- Login through Forgejo: OAuth2 app `woodpecker` in `opentofu/forgejo/woodpecker.tf` (owner `drikadmin`, redirect `https://ci.drik.it/authorize`), which also writes `kv/k8s/woodpecker`. Only members of the Forgejo org `lab` can sign up; admin `mateusz`.
- Sign-in straight to Forgejo: the HTTPRoute redirects `GET /` without the `user_sess` cookie and `GET /login` to `/authorize`; `/login?error=...` still shows the page (no loop on a failed login). Logging out only lasts until the next visit.
- Theme: the UI follows the system theme unless set under User settings (stored per browser); no server default.
- Secrets (OpenBao `kv/k8s/woodpecker`, written by OpenTofu): `agent_secret` (server <-> agent, random), `grpc_secret` (signs agent sessions, random; unset = new one on every server start), `forgejo_client_id`, `forgejo_client_secret`. Woodpecker's own secret store is not used for infrastructure secrets.
- Status checks: Woodpecker posts each pipeline's result to the commit/PR in Forgejo; logs and history in Woodpecker's UI.

## Pipelines
- Every step is its own pod in namespace `woodpecker-pipelines` (`pipelines.yaml`), no privileged pods, no Docker-in-Docker.
- ResourceQuota: 12 GiB memory, 8 CPU (requests) in total: the AUR build (10 GiB; peak 7.6 GiB in December 2026) plus small steps next to it. LimitRange: steps without `resources` get 1 GiB (request = limit) and 100m CPU. Bigger steps set it in `backend_options.kubernetes.resources`.
- Workspace: one PVC per pipeline, StorageClass `nfs-scratch` (nas-1 dataset `hdd1/kube-scratch`: no snapshots, not in restic; RWX, deleted with the PVC), so steps can run on any node.
- NetworkPolicy: steps reach each other, DNS, git.drik.it (internal Gateway) and the internet; nothing else on the home network (10/8, 172.16/12, 192.168/16, 100.64/10).
- No node pinning: the scheduler places step pods.
