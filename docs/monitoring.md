# Monitoring

Metrics, dashboards and alerts for the cluster. Alerts worth acting on go to the Signal group `drik-alarms`, sent by the alarm number.

- `kubernetes/apps/monitoring`: chart victoria-metrics-k8s-stack: VictoriaMetrics (single, 60 days, 30 GiB; the API server's histogram buckets are dropped at scrape, they were over half of all series), vmagent, vmalert, Alertmanager, Grafana, kube-state-metrics, node exporter on every node. No node pins: the scheduler places them; VictoriaMetrics stays where its local volume was first made.
- `kubernetes/apps/blackbox-exporter`: opens every site for the `sites` probe (`monitoring/scrapes.yaml`), through the gateways, like a browser at home.
- Scraped: kubelet, cAdvisor, API server, CoreDNS, kube-state-metrics, node exporter, CloudNativePG pods, Argo CD's application controller, External Secrets, cert-manager, the Envoy proxies (`/stats/prometheus`) and Envoy Gateway, authentik (server, worker, LDAP outpost), the sites (`monitoring/scrapes.yaml`). Not yet: Cilium (needs its own config change), app metrics of other apps. Not: etcd, scheduler, controller manager, kube-proxy (kubeadm binds them to localhost).
- https://grafana.drik.it (internal), login with authentik, group `kube-apiserver-admins` (`opentofu/authentik/grafana.tf`, public client with PKCE; gotcha: a new authentik provider gets no `grant_types`, so set them, else "Invalid grant_type for provider"). Dashboards: see below. Local admin only for a port-forward: Secret `grafana-admin`, made once by External Secrets.
- Backup: the metrics volume has the usual ZFS snapshots and nightly syncoid copy to nas-1, but is left out of nas-1's restic upload to Google Drive (`restic_exclude` in `ansible/host_vars/nas-1.yml`; a new volume, e.g. after a rebuild, needs its path updated there). Its fill level is covered by the VolumeFull alert.
- The chart's own dashboards and rules are off: its sync job would fetch them from GitHub's newest version on every deploy.

## Dashboards
- One ConfigMap per dashboard: `kubernetes/apps/monitoring/dashboard-<name>.yaml` (label `grafana_dashboard: "1"`); Grafana's sidecar loads every such ConfigMap in `monitoring` within seconds, no restart. Not editable in the UI (Grafana's own database is not kept): change the files.
- Made with `scripts/grafana-dashboard.py <name> <dashboard.json> > kubernetes/apps/monitoring/dashboard-<name>.yaml` (points `${DS_...}` placeholders of grafana.com exports at VictoriaMetrics).
- From grafana.com (revision): node-exporter-full 1860 (46), kubernetes-global/-namespaces/-nodes/-pods 15757 (47), 15758 (48), 15759 (40), 15760 (43), victoriametrics 10229 (63), cloudnative-pg 20417 (4), argocd 14584 (1), blackbox 13659 (1). Download: `https://grafana.com/api/dashboards/<id>/revisions/<rev>/download`.
- Iterating: `scripts/grafana-dashboard.py --preview <name> <json> | kubectl apply --server-side -f -` makes `dashboard-preview-<name>` in folder "Preview" (Argo CD doesn't track it); when it's done, the file goes in via PR and `kubectl -n monitoring delete configmap dashboard-preview-<name>`. Queries can be tried first: `kubectl -n monitoring port-forward svc/vmsingle-vm 8428` and http://localhost:8428/vmui.

## Alerts
- `monitoring/rules.yaml`. Only alerts with label `notify: signal` are sent, again every 24 h while they last. When all alerts of a message are resolved, the message gets a ✅ reaction (silent: Signal notifies only the message's author). Without the label they only show in Grafana (Alerting).
- Alertmanager posts its normal webhook to the signal-cli proxy (`POST /v1/alertmanager`, permission `alertmanager`, drik-homelab-helm-charts `charts/signal-cli/files/auth-proxy.py`), which sends one message: one line per firing alert ("Alert: " + its `summary`), and remembers it per alert group for the tick (`<queue>/alertmanager.alerts.json` on signal-cli's volume; if it's lost, "Resolved: ..." lines instead). Alertmanager's own `payload` option can't be used: it reads `+48...` as a number.
- Token: OpenBao `kv/k8s/monitoring` `alertmanager-token`; its rule (number, group) in `kv/k8s/signal-cli` `tokens`, name `alertmanager`. Rule `drikalarm` (receive only, unusable token) keeps the alarm number fetching from Signal. Both made by the private script `monitoring-signal.sh`.

## Servers
- Role `ansible/roles/node_metrics` (`node_metrics_enabled`: groups `baremetal`, `vm`): timer `node-metrics` (every 5 min) writes `/var/lib/node_exporter/textfile/node-metrics.prom`: ZFS pools (`host_zpool_*`: size, allocated, online), failed systemd units (`host_systemd_unit_failed`), on bm-1/bm-2 OpenBao: sealed (`host_openbao_sealed`), Raft committed index (the bm-2 copy must keep up), node certificate end, and its own timestamp. Kubernetes nodes: the cluster's node exporter reads that dir via `/host/root` (values `extraArgs`). bm-1, bm-2, nas-1 (`node_metrics_exporter`): own node exporter (Arch `prometheus-node-exporter`), scraped by `VMStaticScrape hosts` (job `node-exporter`, label `host`).
- nas-1 (`node_metrics_backups`): timer `node-metrics-backups` (hourly) writes `host_backup_timestamp_seconds{kind,source}` from the copies themselves: newest restic snapshot of nas-1 and vps-1 on Google Drive (`restic snapshots --no-lock`), newest syncoid snapshot per `hdd1/backup/<host>`, mtime of `etcd.db` / `openbao.snap` in those copies; plus Google Drive total/used (`rclone about`). A job that "succeeds" without copying still shows up as too old.
- SMART: Arch `prometheus-smartctl-exporter` on hosts with `smart_enabled` (bm-1, bm-2, kube-4, kube-5; drop-in for VMs like smartd), `VMStaticScrape smartctl`. ufw on bm/nas lets the Kubernetes nodes reach 9100/9633 (`node_metrics_scrapers`); kube nodes run without ufw.
- Alerts (group `servers`): HostDown, HostMetricsStale (script not running, its file missing or unreadable), UnitFailed, PoolNotOnline, PoolFull (85 %), BackupTooOld (restic 48 h, others 36 h), BackupCheckFailed (restic/Drive listing failed), BackupMissing and DiskMissing (seen in the last 2 days, gone now), GoogleDriveFull, OpenBaoSealed, OpenBaoCopyBehind, OpenBaoCertExpiring (30 days), DiskFailing, DiskErrorsGrowing (reallocated/pending/uncorrectable grew within a day), NvmeErrors. No alert on NVMe wear percentage: bm-2's Samsung 980 is past 100 % already; see Grafana. ScrapeFailing leaves out the host node exporters (HostDown covers them); a dead smartctl exporter shows as ScrapeFailing.
- Not covered here: vps-1, mail-1, bao-1 (VPSes never connect home; step 3 of the monitoring plan).

## Test
A fake alert; about 5 minutes later it gets the tick:
```
kubectl -n monitoring port-forward svc/vmalertmanager-vm 9093 &
curl -s -XPOST localhost:9093/api/v2/alerts -H 'Content-Type: application/json' -d "[{\"labels\":{\"alertname\":\"Test\",\"notify\":\"signal\"},\"annotations\":{\"summary\":\"Test alert\"},\"endsAt\":\"$(date -u -d '+5 min' +%FT%TZ)\"}]"
```
Rules and their state: Grafana, Alerting > Alert rules, or `kubectl -n monitoring port-forward svc/vmalert-vm 8080` and http://localhost:8080.
