# oCIS + authentik login settings

oCIS (`kubernetes/main/apps/ocis`, Flux HelmRelease) logs in via authentik (`https://auth.drik.it/application/o/ocis/`).

## Set in the authentik DB (not in this repo)
OpenTofu here only manages users/groups. These were changed by hand on 2026-12-05 (`kubectl -n authentik exec deploy/authentik-server -- ak shell -c "..."`):
- User login stages `default-authentication-login`, `default-source-authentication-login`, `default-source-enrollment-login`: `session_duration=weeks=4` (was `seconds=0` = session ends when the browser closes).
- OAuth2 providers `ocis-client-provider`, `ocis-android-provider`, `ocis-ios-provider`: `access_token_validity=hours=1` (was `minutes=5`). Refresh tokens rotate on every refresh; with 5 min a single lost token write logged the apps out ("Revoked refresh token was used" events).
- `ocis-web-provider`: added the `offline_access` scope mapping.

## In this repo
- `ocis-values.yaml`: `services.web.config.oidc.webClientScope` includes `offline_access`, so oCIS web gets a refresh token.

## Gotcha: oCIS HelmRelease has been failing
The `ocis` GitRepository tracks `owncloud/ocis-charts` `main` (chart 0.8.0 now). `version: 0.7.*` does not apply to git sources. Since then every upgrade fails the chart schema (`purgeExpiredTrashBinItems.*DeleteBefore` pattern, `features.sharing.users.search.showUserEmail`). Value changes here do **not** reach the cluster until that is fixed. Check: `kubectl -n ocis get helmrelease ocis`.
