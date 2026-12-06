# Cilium

HelmRelease `kube-system/cilium` (`kubernetes/main/apps/cilium/`). Values: only resources; everything else chart defaults: VXLAN tunnel, kube-proxy kept (`kube-proxy-replacement: false`), cluster-pool IPAM 10.0.0.0/8 (/24 per node), Hubble on (no relay/UI), Envoy DaemonSet. First installed as 1.15.1 (2024-02).

## Upgrade
- One minor at a time, latest patch of the current minor first (only tested path). Pin exact versions: a `1.17.*` range auto-upgraded to 1.17.4 in 2025-05 and failed (Helm upgrade cancelled, DaemonSet gone), pinned back to 1.17.3.
- Read the minor's upgrade notes: https://docs.cilium.io/en/v1.X/operations/upgrade/
- Before the PR, diff the rendered chart with the live values:
  ```
  helm -n kube-system get values cilium -o yaml > values.yaml
  helm template cilium cilium --repo https://helm.cilium.io --version <old|new> -n kube-system -f values.yaml > r-<ver>.yaml
  ```
- Before merge, pre-pull the new images with the preflight DaemonSet, wait until READY equals the cilium pod count, then delete it:
  ```
  helm template cilium cilium --repo https://helm.cilium.io --version <new> -n kube-system --set preflight.enabled=true --set agent=false --set operator.enabled=false > preflight.yaml
  kubectl create -f preflight.yaml
  kubectl -n kube-system get ds cilium-pre-flight-check
  kubectl delete -f preflight.yaml
  ```
- After merge: `flux reconcile hr -n kube-system cilium --with-source`, then
  ```
  kubectl -n kube-system rollout status ds/cilium ds/cilium-envoy deploy/cilium-operator
  kubectl -n kube-system exec ds/cilium -c cilium-agent -- cilium-dbg status --brief
  kubectl -n kube-system exec ds/cilium -c cilium-agent -- cilium-health status
  ```
- Rollback: revert the PR (Flux downgrades the chart), or `helm -n kube-system rollback cilium <rev>` with Flux suspended.

## Version notes
- 1.18: `upgradeCompatibility` renders the same as unset for our values (not set). Identity labels gain the service account (brief identity churn on upgrade). Session affinity on by default. L2 neighbor discovery off by default (unused). CiliumExternalWorkload CRD removed upstream: `kubectl delete crd ciliumexternalworkloads.cilium.io` once on 1.18 (no objects).
- 1.19: mutual auth (`mesh-auth-enabled`) off by default (unused: only Kubernetes NetworkPolicies). New defaults: PLPMTUD `blackhole`, `enable-no-service-endpoints-routable`. `toServices`+`toPorts` egress denies when the Service has no backends (no Cilium policies here). Upgrade resets L7 proxy (Envoy) connections.
- 1.20: supports Kubernetes 1.33–1.36 (1.37 needs 1.21). Mutual auth deprecated. CNI spec default 1.0.0 (our conflist is Cilium-generated). Hubble certs from Helm last one year and renew only on chart re-render: upgrade/re-render at least yearly. `cilium_agent_bootstrap_seconds` and operator IPAM metrics removed.
