# Monitoring

Metrics, dashboards and alerts for the cluster. Alerts worth acting on go to the Signal group `drik-alarms`, sent by the alarm number.

- `kubernetes/apps/monitoring`: chart victoria-metrics-k8s-stack: VictoriaMetrics (single, 90 days, 30 GiB), vmagent, vmalert, Alertmanager, Grafana, kube-state-metrics, node exporter on every node. No node pins: the scheduler places them; VictoriaMetrics stays where its local volume was first made.
- `kubernetes/apps/blackbox-exporter`: opens every site for the `sites` probe (`monitoring/scrapes.yaml`), through the gateways, like a browser at home.
- Scraped: kubelet, cAdvisor, API server, CoreDNS, kube-state-metrics, node exporter, CloudNativePG pods, Argo CD's application controller, External Secrets, cert-manager, the Envoy proxies (`/stats/prometheus`) and Envoy Gateway, authentik (server, worker, LDAP outpost), the sites (`monitoring/scrapes.yaml`). Not yet: Cilium (needs its own config change), app metrics of other apps. Not: etcd, scheduler, controller manager, kube-proxy (kubeadm binds them to localhost).
- https://grafana.drik.it (internal), login with authentik, group `kube-apiserver-admins` (`opentofu/authentik/grafana.tf`, public client with PKCE). Dashboards come from grafana.com at fixed revisions (`grafana.dashboards` in values). Local admin only for a port-forward: Secret `grafana-admin`, made once by External Secrets.
- The chart's own dashboards and rules are off: its sync job would fetch them from GitHub's newest version on every deploy.

## Alerts
- `monitoring/rules.yaml`. Only alerts with label `notify: signal` are sent, again every 24 h while they last. When all alerts of a message are resolved, the message gets a ✅ reaction (silent: Signal notifies only the message's author). Without the label they only show in Grafana (Alerting).
- Alertmanager posts its normal webhook to the signal-cli proxy (`POST /v1/alertmanager`, permission `alertmanager`, drik-homelab-helm-charts `charts/signal-cli/files/auth-proxy.py`), which sends one message: one line per firing alert ("Alert: " + its `summary`), and remembers it per alert group for the tick (`<queue>/alertmanager.alerts.json` on signal-cli's volume; if it's lost, "Resolved: ..." lines instead). Alertmanager's own `payload` option can't be used: it reads `+48...` as a number.
- Token: OpenBao `kv/k8s/monitoring` `alertmanager-token`; its rule (number, group) in `kv/k8s/signal-cli` `tokens`, name `alertmanager`. Rule `drikalarm` (receive only, unusable token) keeps the alarm number fetching from Signal. Both made by the private script `monitoring-signal.sh`.

## Test
A fake alert; about 5 minutes later it gets the tick:
```
kubectl -n monitoring port-forward svc/vmalertmanager-vm 9093 &
curl -s -XPOST localhost:9093/api/v2/alerts -H 'Content-Type: application/json' -d "[{\"labels\":{\"alertname\":\"Test\",\"notify\":\"signal\"},\"annotations\":{\"summary\":\"Test alert\"},\"endsAt\":\"$(date -u -d '+5 min' +%FT%TZ)\"}]"
```
Rules and their state: Grafana, Alerting > Alert rules, or `kubectl -n monitoring port-forward svc/vmalert-vm 8080` and http://localhost:8080.
