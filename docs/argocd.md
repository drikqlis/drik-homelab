# Argo CD

Being introduced (2026-12): Flux (`kubernetes/main`) still deploys every app. Argo CD only shows what it would change; nothing syncs by itself yet.

- `kubernetes/apps/<app>/`: `app.yaml` (chart + version), `values.yaml`, every other file is applied as it is. The ApplicationSet `apps` (`kubernetes/apps/argocd/applicationset.yaml`) makes one Application per folder. Argo CD manages itself the same way.
- New app: a new folder with `app.yaml` and `values.yaml`.
- Removing a folder removes the Application, not the app: delete the app's own objects by hand. Don't delete the namespace without checking what else is in it (`subgen` shares one with `bazarr`, `cilium` and `csi-driver-nfs` are in `kube-system`).
- https://argocd.drik.it (internal), login with authentik, group `kube-apiserver-admins`, public client with PKCE (`opentofu/authentik/argocd.tf`). No local admin; without authentik use `kubectl`.
- Everything is applied server-side. Fields Helm set before the move are still owned by `helm-controller` too, so removing them from Git doesn't remove them from the cluster: clear its `managedFields` after the move.

## Install on a new cluster
```
cd kubernetes/apps/argocd
helm install argocd argo-cd --repo https://argoproj.github.io/argo-helm --version <version in app.yaml> -n argocd --create-namespace -f values.yaml
kubectl apply --server-side -f applicationset.yaml -f httproute.yaml
```
