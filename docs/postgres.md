# PostgreSQL (CloudNativePG)

Every app database is a CloudNativePG `Cluster` in the app's folder (`kubernetes/apps/<app>/database.yaml`). Operator: `kubernetes/apps/cloudnative-pg`.

## Versions: one place
- ClusterImageCatalogs in `kubernetes/apps/cloudnative-pg/image-catalogs.yaml`: `postgresql` (plain CloudNativePG image) and `vectorchord` (Immich, needs the VectorChord extension). Clusters use `imageCatalogRef` (catalog + `major`), never `imageName`.
- Minor update (e.g. 18.7 -> 18.8): change the image in the catalog, one PR. Every cluster on that catalog restarts with the new image (single-instance databases: a few seconds down; authentik's 2 instances switch over).
- `vectorchord`: only versions Immich supports (Immich release notes), so it may lag behind `postgresql`.
- Major update (18 -> 19): add `major: 19` to the catalog, then per cluster CloudNativePG's major upgrade (`major` in `imageCatalogRef`; offline, pg_upgrade). Take a ZFS snapshot first.

## New database
Copy `database.yaml` from vaultwarden (ExternalSecret for the owner password + Cluster), `imageCatalogRef` name `postgresql`. Memory request = limit. No node pinning: the scheduler picks the node, the `localpv-nvme` volume keeps it there.

## Backups
No Barman/S3: the volumes are in the ZFS snapshot chain (hourly, nas-1 nightly, Google Drive) ([zfs-snapshots.md](zfs-snapshots.md), [backups.md](backups.md)). PostgreSQL starts from such a snapshot like after a power cut. Restore: a temporary Cluster, hibernate it, copy the snapshot from nas-1 into its volume, wake it (tested 2026-12-09 with vaultwarden; script and exact steps in the private homelab notes).
