# Argo CD

Deploys everything in `kubernetes/apps` from `main`, about a minute after a push. Flux (`kubernetes/main`) is paused and gets removed soon: changes there do nothing.

- `kubernetes/apps/<app>/`: `app.yaml` (chart + version), `values.yaml`, every other file is applied as it is. The ApplicationSet `apps` (`kubernetes/apps/argocd/applicationset.yaml`) makes one Application per folder. Argo CD manages itself the same way.
- New app: a new folder with `app.yaml` and `values.yaml`.
- What's removed from Git is removed from the cluster, and changes made by hand are undone. Deleted volumes keep their data (reclaim policy Retain).
- Removing a whole folder removes the Application, not the app: delete the app's own objects by hand. Don't delete the namespace without checking what else is in it (`subgen` shares one with `bazarr`, `cilium` and `csi-driver-nfs` are in `kube-system`).
- https://argo.drik.it (internal), login with authentik, group `kube-apiserver-admins`, public client with PKCE (`opentofu/authentik/argocd.tf`). No local admin; without authentik use `kubectl`.
- Everything is applied server-side. Fields Helm set before the move are still owned by `helm-controller` too, so removing them from Git doesn't remove them from the cluster: clear its `managedFields` after the move.

## Pause an app
To change something by hand; `true` or a `null` turns it on again.
```
kubectl -n argocd patch application <app> --type merge -p '{"spec":{"syncPolicy":{"automated":{"enabled":false}}}}'
```

## New image versions
Argo CD Image Updater looks for new images of jagodanki, wish-journal and dagonite-empire(-dev) every minute and commits the tag to the app's `values.yaml` (`kubernetes/apps/argocd-image-updater/image-updater.yaml`). It pushes with the GitHub deploy key `argocd-image-updater`, private half in OpenBao `kv/k8s/argocd-image-updater` (`sshPrivateKey`).

## Install on a new cluster
```
cd kubernetes/apps/argocd
helm install argocd argo-cd --repo https://argoproj.github.io/argo-helm --version <version in app.yaml> -n argocd --create-namespace -f values.yaml
kubectl apply --server-side -f applicationset.yaml -f httproute.yaml
```
