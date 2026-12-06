# Kubernetes (kubeadm)

Cluster built with kubeadm by the Ansible `kubernetes` role: kube-1..3 control plane (stacked etcd, kube-vip), kube-4/5 workers. kube-proxy runs next to Cilium.

## Package versions
- `kubernetes_version`, `kubernetes_containerd_version`, `kubernetes_runc_version` in `ansible/group_vars/kube_nodes/defaults.yml` (`<ver>-<pkgrel>`, e.g. `1.36.4-1`). kubeadm/kubelet (+ kubectl on control plane), containerd and runc come from the Arch archive (`https://archive.archlinux.org/packages/<letter>/<pkg>/...`, signed), pacman `IgnorePkg` keeps them there.
- Ansible installs that version only where a package is missing (new nodes). An installed version changes only when named in `kubernetes_upgrade_packages`, so a normal run never upgrades kubelet behind a drain:
  ```
  uv run ansible-playbook configure.yml -l <node> -t kubernetes_packages -e '{"kubernetes_upgrade_packages":["kubeadm"]}'
  ```
- Version support: Cilium, cert-manager and Flux each list the Kubernetes versions they support; check them before a minor upgrade (docs/cilium.md, docs/cert-manager.md, docs/flux.md).

## Container runtime
- containerd config `/etc/containerd/config.toml` comes from the role template (`-t containerd`): version 3, only `SystemdCgroup = true`, everything else containerd defaults. A run writes it but never restarts containerd; it applies at the next containerd restart (drain first).
- Upgrade containerd/runc per node, workers last: `kubectl drain`, Ansible `-t kubernetes_packages,containerd` with `["runc","containerd"]`, `systemctl restart containerd && systemctl restart kubelet`, wait for the node's DaemonSet pods, `kubectl uncordon`. Running containers survive a containerd restart.
- Check: `crictl info | jq .config.containerd.runtimes.runc.options.SystemdCgroup` = true, pods under `/sys/fs/cgroup/kubepods.slice`, `ctr deprecations list` empty. kubelet takes the cgroup driver from containerd (not from its own config).
- Changing the cgroup driver of a node: drain, `systemctl stop kubelet`, `crictl rmp -fa`, restart containerd, start kubelet. Until 2026-12 the role patched the default config with `lineinfile`, which missed on kube-5 (version 3 default): it ran with cgroupfs.

## OIDC
API server OIDC flags (`--oidc-issuer-url`, `--oidc-client-id`, `--oidc-username-claim`, `--oidc-groups-claim`) live in the cluster's kubeadm config (`kubeadm-config` ConfigMap, `ClusterConfiguration.apiServer.extraArgs`), so `kubeadm upgrade` and control-plane joins keep them. Values: Bitwarden (`kubernetes_oidc_*`). The role's `kube-oidc` task only adds them to the manifest where they are missing (fresh cluster: also add them to the kubeadm config). Before 2026-12 they were only in the manifest and every upgrade dropped them.

## Upgrade one minor (official kubeadm order)
Skew rules: one minor at a time; control plane before kubelets; kubelet may be older, never newer than the API server.
1. PR: bump `kubernetes_version`. Fresh etcd snapshot: `systemctl start etcd-backup.service` on kube-1 (docs/backups.md).
2. kube-1: kubeadm package (Ansible `-t kubernetes_packages`, `["kubeadm"]`), then `kubeadm upgrade plan` and `kubeadm upgrade apply v<ver>`.
3. kube-2, kube-3, then kube-4, kube-5: kubeadm package, then `kubeadm upgrade node`.
4. Each node, control plane first, workers last: `kubectl drain <node> --ignore-daemonsets --delete-emptydir-data`, Ansible `-t kubernetes_packages` with `["kubelet","kubectl"]`, `systemctl daemon-reload && systemctl restart kubelet`, `kubectl uncordon <node>`. Pods with local PVCs (zfs-localpv on kube-4/5) stay down until their node is back.
5. Check: `kubectl get nodes` (all on the new version), Flux HR/KS back to baseline, `cilium-dbg status`.

## Notes
- Running 1.36.4 (2026-12-06), etcd 3.6.8, containerd 2.4.3, runc 1.6.0. 1.37 when Cilium and cert-manager list it.
- The Arch archive has only the patches Arch built (1.35 stops at 1.35.4 while upstream has more): pick the newest archive version per minor and pass it to `kubeadm upgrade apply v<ver>`.
- `kubeadm upgrade node` also rewrites the kubelet config: restart kubelet afterwards even when the kubelet version stays.
- Drain times: control plane ~30 s, workers up to ~5 min (aurutils re-owns its NFS volume on start).
- After drains, Kustomizations can stay red on health-check timeouts from the drain: `flux reconcile ks <name>`.
- Images pinned only by minor (e.g. chart defaults derived from the cluster version) can vanish or not exist: a drain moves pods and forces a fresh pull (oauth2-proxy wait-for-redis, PR #55).
