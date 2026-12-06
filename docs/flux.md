# Flux

Flux reconciles `kubernetes/main` (GitRepository `flux-system`, Kustomization `flux-system` → `kubernetes/main/bootstrap`). Installed from `kubernetes/main/bootstrap/flux-system/gotk-components.yaml` (generated, do not edit) + `gotk-sync.yaml` + a resource patch in `kustomization.yaml`.

## Upgrade the controllers
- Running 2.10.1 (supports Kubernetes 1.35–1.37, each with a minimum patch: 1.36.1+, 1.37.0+). 2.10 notes: notification Alert/Provider APIs are v1, ImageRepository tags live in Flux storage (one rescan after the upgrade), RBAC no longer grants `serviceaccounts/token` (we use no workload identity).
- One minor at a time (official guide: https://github.com/fluxcd/flux2/discussions/5572). Before a minor that removes API versions: `flux migrate -f kubernetes --version=<minor>` (repo) and `flux migrate` (cluster). Cluster migrate done when every Flux CRD's `status.storedVersions` lists only the newest version.
- Generate with the CLI of the target version (newer CLIs refuse older targets; official binaries from the GitHub release, check `checksums.txt`):
  ```
  flux install --version=v2.X.Y \
    --components-extra=image-reflector-controller,image-automation-controller \
    --cluster-domain=cluster.drik.it --export \
    > kubernetes/main/bootstrap/flux-system/gotk-components.yaml
  ```
- `--cluster-domain=cluster.drik.it` is required: the cluster DNS domain is not `cluster.local`. Without it the controllers cannot reach each other and Flux stops applying (2026-12-06, PR #36).
- Check before the PR: `kubectl kustomize kubernetes/main/bootstrap/flux-system | kubectl apply --dry-run=server -f -`.
- After merge: `flux reconcile ks flux-system --with-source`, `flux check` (CLI matching the cluster version). The source-controller restarts with empty storage: HelmReleases show "does not have an artifact" for a few minutes.

## Flux broken (cannot apply its own fix)
Apply the flux-system kustomization by hand, the way Flux does:
```
kubectl apply --server-side --field-manager=kustomize-controller --force-conflicts -k kubernetes/main/bootstrap/flux-system
```

## Gotchas
- A changed values ConfigMap (`valuesFrom`) is applied only at the HelmRelease interval (15-30 min), not when the Kustomization applies it. Apply now: `flux reconcile hr <name> -n <ns> --force`.
