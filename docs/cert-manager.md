# cert-manager

HelmRelease `cert-manager/cert-manager` (`kubernetes/main/apps/cert-manager/`), CRDs from the chart (`crds.enabled`). ClusterIssuers `letsencrypt-prod`/`letsencrypt-staging`: ACME DNS01 via Cloudflare (API token from 1Password, `cert-manager-api-token.yaml`), lookups over DoH (1.1.1.1, 8.8.8.8). Certificates: the wildcard `drik-it-wildcard` for the Gateways (docs/gateway.md) plus explicit Certificate resources where an app needs its own (authentik). No Ingress/ingress-shim since 2026-12-06.

## Gotchas
- `--enable-certificate-owner-ref=true`: deleting a Certificate deletes its Secret too. A Certificate owned by another object (ingress-shim: the Ingress) goes with that owner.

## Upgrade
- One minor at a time, exact version pinned (no ranges), latest patch of each minor. Upgrade notes: https://cert-manager.io/docs/releases/upgrading/upgrading-1.X-1.Y
- Diff the rendered chart before the PR:
  ```
  helm -n cert-manager get values cert-manager -o yaml > values.yaml
  helm template cert-manager cert-manager --repo https://charts.jetstack.io --version v<ver> -n cert-manager -f values.yaml > r-<ver>.yaml
  ```
- After merge: `kubectl -n cert-manager rollout status deploy`, all Certificates Ready, webhook answers (`kubectl apply --dry-run=server` of a Certificate), no unexpected new CertificateRequests.

## Version notes
- 1.18: private key `rotationPolicy` default `Always` (new key on each renewal), `revisionHistoryLimit` default 1 (old CertificateRequests garbage-collected).
- 1.19: skip 1.19.0 (unneeded re-issues); ACME metrics label `path` → `action`.
- 1.20: containers run as UID/GID 65532.
- 1.21: chart drops `prometheus.servicemonitor.targetPort`/`path` values (unused here); metrics port renamed `http-metrics`; DoH responses capped at 128 KB.
