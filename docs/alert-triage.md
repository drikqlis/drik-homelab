# Alert triage

For an agent session started from the Signal group `drik-alarms` (how: [monitoring.md](monitoring.md#alerts)). The prompt lists the alerts: the one asked about, the other open ones, and the ones the user acked (known, still firing).

## Rules
- Investigate read-only on the live cluster and servers: no `kubectl apply/edit/delete/rollout`, no Ansible or OpenTofu runs except `--check` / `plan`, no restarts, no writes on the servers.
- Proposed code/config fixes **may** be opened as a PR on a new branch in this repo (or pushed to an existing open fix PR if asked), never pushed directly to `main` and never merged — the user reviews and merges.
- Never set Kubernetes `limits` different from `requests` (always keep `requests == limits` for predictable scheduling and no surprise OOM evictions).
- Read the docs first: `README.md`, [monitoring.md](monitoring.md), and the doc of the affected area (`docs/<topic>.md`: [smart.md](smart.md), [zfs.md](zfs.md), [backups.md](backups.md), [openbao.md](openbao.md), ...). Then only the code and live state you need.
- The rule behind each alert is in `kubernetes/apps/monitoring/rules.yaml`: check what it really measures before concluding.
- Don't print secrets (Secret values, tokens, keys). This repo is public: nothing private goes into it.
- Acked alerts are known: mention them only if they are related to a new one or got worse.

## Where to look
- Metrics: `kubectl -n monitoring port-forward svc/vmsingle-vm 8428`, then `curl -s localhost:8428/api/v1/query --data-urlencode 'query=...'` (history: `query_range`). Rule state: `svc/vmalert-vm 8080`, `/api/v1/alerts`.
- Cluster: `kubectl get/describe/logs`, events (`kubectl get events -A --sort-by=.lastTimestamp`), Argo CD app status (`kubectl -n argocd get applications`).
- Servers (ssh, read-only): `systemctl --failed`, `journalctl -u <unit>`, `zpool status`, `smartctl -a`, the metrics file `/var/lib/node_exporter/textfile/node-metrics*.prom`.

## Report (one per alert, short)
1. **Cause**: what is wrong and why, with the evidence (query result, log line).
2. **Impact**: what breaks or is at risk now, and how soon.
3. **Urgency**: now / today / this week / can wait.
4. **Fix**: the proposed change (commands, file and line, or PR outline) and its risk. Say if it needs downtime.
5. **False alarm?** If the rule fires wrongly, say why and how to change the rule.

End with one line: what you recommend doing first.
