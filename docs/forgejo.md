# Forgejo (git.drik.it)

Own git server: private repos, container and Helm registry. Internal Gateway only.

## Where
- App `kubernetes/apps/forgejo`: chart `oci://code.forgejo.org/forgejo-helm/forgejo` (Argo CD OCI repo `forgejo` in `argocd/values.yaml`), Forgejo version pinned in `values.yaml` `image.tag` (newest stable, not the chart's LTS default; user 2026-12-12: update often). Update: bump `image.tag` (and the chart `version` in app.yaml) in one PR; read the Forgejo release notes for breaking changes first. No downgrades: a newer version migrates the database.
- No node pinning: the scheduler picks the node on the first start, the `localpv-nvme` volumes then keep the pod and database there (moves: Homelab rightsizing task). Database CloudNativePG `forgejo-db` (8 GiB), data PVC `forgejo-data` (50 GiB: repos, packages, attachments, `app.ini`). Both PVCs are in the ZFS snapshots + syncoid to nas-1 ([zfs-snapshots.md](zfs-snapshots.md)).
- Login: authentik OpenID Connect (`opentofu/authentik/forgejo.tf`), users made on first login (username = authentik username). Access and Forgejo admin: authentik group `forgejo-admins`. Self-registration only through authentik (`ALLOW_ONLY_EXTERNAL_REGISTRATION`; with `DISABLE_REGISTRATION` the OIDC login could not create accounts).
- Sign-in goes straight to authentik: the HTTPRoute redirects `GET /user/login` to `/user/oauth2/authentik` (Forgejo has no auto-redirect of its own). Password form: `https://git.drik.it/user/login?local=1`. Start page: Explore (repo list). Default theme `forgejo-dark` for new users (existing users: Settings > Appearance).
- Not logged in: Explore (repos, users, orgs, code search) needs login, users are `limited` (profiles only for logged-in users; `DEFAULT_USER_VISIBILITY`, existing users set by hand). Orgs stay public so packages are pullable without login (an org page shows its name and packages). The global `[service] REQUIRE_SIGNIN_VIEW` stays off: it would also block anonymous package pulls.
- Break-glass admin `drikadmin` (`admin` is a reserved name in Forgejo; local password) for when authentik is down: `bao kv get -mount=kv -field=admin_password k8s/forgejo`. The chart resets it to that value on every start.
- Secrets (OpenBao `kv/k8s/forgejo`): `db_password`, `oauth_client_secret` (same value as `forgejo_client_secret` in `kv/opentofu/authentik/variables`), `admin_password`. Mail login: the shared `kv/k8s/shared/smtp-noreply` ([openbao.md](openbao.md)). Forgejo's own `SECRET_KEY`/`INTERNAL_TOKEN` are generated on the first start and live in `app.ini` on the data PVC.
- Webhooks only to `ci.drik.it` (`[webhook] ALLOWED_HOST_LIST`; the default `external` blocks private addresses, and ci.drik.it is 192.168.101.12). A new webhook target goes into that list.
- Mail: notifications from `DrikGit <noreply@drik.it>` over mail.drik.it:465.
- New repos get the default branch `master`; pushed repos keep theirs.
- Metrics: `/metrics` on the pod (VMPodScrape `forgejo`), blocked on the Gateway (404). In the `sites` check.

- OpenTofu `opentofu/forgejo` (provider go-gitea/gitea, Forgejo's API is Gitea-compatible): orgs `lab`, `apps`, `mods`, `ai`, `forks` and their owners, OAuth2 apps (Woodpecker). Token of `drikadmin` in `kv/opentofu/forgejo/provider` (`token`). Users and repos are not in OpenTofu.

- Bot user `drikbot` (OpenTofu `drikbot.tf`, avatar = DrikBot's Signal picture): team `bots` in `lab` (code + packages write) and `apps` (code read, packages write). Token (`write:repository`, `write:package`, `read:user`) in `kv/k8s/shared/forgejo-drikbot` (`username`, `token`): Argo CD, the Image Updater, CI image pushes. Made with `forgejo admin user generate-access-token --username drikbot` (the provider can only make tokens for its own user).

## Use
- Clone/push over HTTPS only (no SSH): `git clone https://git.drik.it/<org>/<repo>.git`. Auth for git and registries: a personal access token (Settings > Applications) as the password.
- Push to a new path creates the repo (private) or org: `git push https://git.drik.it/<org>/<repo>.git main`.
- Packages (images, charts) are readable without login when the owner (org) is public; repos stay private. Images: `git.drik.it/<org>/<image>:<tag>` (`docker login git.drik.it`). Helm: `https://git.drik.it/api/packages/<org>/helm`.

## Gotchas
- `strategy: Recreate` (chart default): one pod with an RWO volume, a short outage on every rollout.
- Changing the authentik source: edit `gitea.oauth` in values; the init container updates the auth source by name on the next start.
- The DNS override `git.drik.it` -> internal Gateway is set by hand in OPNsense ([gateway.md](gateway.md)).
