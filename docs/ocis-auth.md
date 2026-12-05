# oCIS + authentik login settings

oCIS (`kubernetes/main/apps/ocis`, Flux HelmRelease) logs in via authentik (`https://auth.drik.it/application/o/ocis/`).

## Set in the authentik DB (not in this repo)
OpenTofu here only manages users/groups. These were changed by hand on 2026-12-05 (`kubectl -n authentik exec deploy/authentik-server -- ak shell -c "..."`):
- User login stages `default-authentication-login`, `default-source-authentication-login`, `default-source-enrollment-login`: `session_duration=weeks=4` (was `seconds=0` = session ends when the browser closes).
- OAuth2 providers `ocis-client-provider`, `ocis-android-provider`, `ocis-ios-provider`: `access_token_validity=hours=1` (was `minutes=5`). Refresh tokens rotate on every refresh; with 5 min a single lost token write logged the apps out ("Revoked refresh token was used" events).
- `ocis-web-provider`: added the `offline_access` scope mapping.

## In this repo
- `ocis-values.yaml`: `services.web.config.oidc.webClientScope` includes `offline_access`, so oCIS web gets a refresh token.

## oCIS chart source (Flux)
- `bootstrap/helm-repos/ocis-helm-repo.yaml` pins `owncloud/ocis-charts` to commit `1614726` = last chart 0.7.x (oCIS 7.1.x). `version: 0.7.*` in the HelmRelease does not limit git sources, so tracking `main` pulled chart 0.8.0 (oCIS 8 baseline) and every upgrade failed the values schema (~8400 failures, release stuck at revision 33 from 2025-04-03).
- Chart schema needs Go durations: `purgeExpiredTrashBinItems.*DeleteBefore: 720h` (was `30d`, rejected).
- oCIS 8 upgrade later: move the pin to a 0.8.x commit + image tag together; replace `features.sharing.users.search.showUserEmail: true` with `displayedAttributes: [mail]`.
- Check: `kubectl -n ocis get helmrelease ocis` (Ready=True) and `helm -n ocis history ocis`.

## NATS startup probe
- The chart hard-codes the NATS liveness probe (`ocis.livenessProbe`: /healthz, 60 s delay, 3 x 20 s). After an unclean stop NATS rebuilds its JetStream index (2026-12-05: `KV_activitylog` took 2m40s), the probe killed it mid-recovery in a loop and oCIS stayed down.
- `ocis-helmrelease.yaml` `postRenderers` adds a `startupProbe` (same endpoint, up to 10 min); liveness only starts after it passes.
- After any NATS restart, restart the other oCIS deployments (not nats): `kubectl -n ocis get deploy -o name | grep -v '/nats$' | xargs kubectl -n ocis rollout restart`.
