# Argo CD

Deploys everything in `kubernetes/apps` from `master` of https://git.drik.it/lab/driklab (Forgejo, [forgejo.md](forgejo.md)), about a minute after a push. Login to Forgejo: repository credentials `forgejo-repo-creds` (`kubernetes/apps/argocd/external-secret.yaml`, user `drikbot`, `kv/k8s/shared/forgejo-drikbot`) for everything under https://git.drik.it.

- `kubernetes/apps/<app>/`: `app.yaml` (chart + version), `values.yaml`, every other file is applied as it is. The ApplicationSet `apps` (`kubernetes/apps/argocd/applicationset.yaml`) makes one Application per folder. Argo CD manages itself the same way.
- New app: a new folder with `app.yaml` and `values.yaml`.
- What's removed from Git is removed from the cluster, and changes made by hand are undone. Deleted volumes keep their data (reclaim policy Retain).
- Removing a whole folder removes the Application, not the app: delete the app's own objects by hand. Don't delete the namespace without checking what else is in it (`subgen` shares one with `bazarr`, `cilium` and `csi-driver-nfs` are in `kube-system`).
- https://argo.drik.it (internal), login with authentik, group `kube-apiserver-admins`, public client with PKCE (`opentofu/authentik/argocd.tf`). No local admin; without authentik use `kubectl`.
- Everything is applied server-side.

## Pause an app
To change something by hand; `true` or a `null` turns it on again.
```
kubectl -n argocd patch application <app> --type merge -p '{"spec":{"syncPolicy":{"automated":{"enabled":false}}}}'
```

## New image versions
Argo CD Image Updater looks for new images of jagodanki, wish-journal and dagonite-empire(-dev) every minute and commits the tag to the app's `values.yaml` (`kubernetes/apps/argocd-image-updater/image-updater.yaml`). It pushes to `master` over HTTPS as `drikbot` (token in `kv/k8s/shared/forgejo-drikbot`).

## Install on a new cluster
```
cd kubernetes/apps/argocd
helm install argocd argo-cd --repo https://argoproj.github.io/argo-helm --version <version in app.yaml> -n argocd --create-namespace -f values.yaml
kubectl apply --server-side -f applicationset.yaml -f httproute.yaml -f external-secret.yaml
```
The repo is private: the ExternalSecret (External Secrets + OpenBao running) or a hand-made `repo-creds` Secret must exist before Argo CD can read it. Forgejo itself is deployed from this repo: if Forgejo is down, Argo CD keeps what runs and deploys nothing; bring Forgejo back with `helm` from a local clone (`kubernetes/apps/forgejo`), Argo CD continues.
