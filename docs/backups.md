# Off-site backups (restic → Google Drive)

Role `ansible/roles/restic`, enabled per host with `restic_enabled: true` (nas-1, vps-1).

## How it works
- systemd timer `restic-backup.timer` runs `/opt/restic/backup.sh` nightly (`restic_backup_run_hour`).
- One repo per host: `rclone:gdrive:restic/<hostname>`. restic talks to Drive through rclone, no local copy.
- `/opt/restic/env.sh` sets the repo, password file and rclone config; source it for manual commands.
- restic encrypts (AES-256, password-derived key) before upload; Drive only holds encrypted pack files.
- The script creates the repo on the first run, backs up `restic_backup_dirs`, runs `forget` (keep 14 daily / 4 weekly / 6 monthly) nightly and `prune --max-unused 30%` + `check` weekly (Sunday). Weekly prune keeps re-uploads of repacked files low.
- Exit code of the unit = worst of backup/forget/prune/check; `systemctl status restic-backup` shows failures.

## Secrets (Bitwarden item `group_vars_all`)
`restic_password`, `restic_rclone_client_id`, `restic_rclone_client_secret`, `restic_rclone_token` (single-line JSON from `rclone config`).

## Google Drive access (once)
1. Google Cloud Console: project, enable Drive API, OAuth consent screen (external, publish it: in testing mode refresh tokens expire after 7 days), OAuth client of type "Desktop app".
2. On a PC: `rclone config` → new remote `gdrive`, type `drive`, the client id/secret, scope `drive.file`, auto config (browser login). Copy the `token = {...}` line value to Bitwarden.
3. `drive.file`: rclone sees only files it created, not the rest of the Drive.

## Gotchas
- rclone saves refreshed access tokens into its config. Ansible owns `/opt/restic/rclone.conf`; `env.sh` copies it to `/run/restic/rclone.conf` and rclone writes only to the copy. Google refresh tokens don't change on refresh, so the one in Bitwarden stays valid (unless revoked or unused for 6 months).
- Token stops working (revoked, unused 6 months): `rclone config reconnect gdrive:` on a PC, new `{...}` into Bitwarden, rerun the role.
- systemd units have no `$HOME`: `env.sh` sets `RESTIC_CACHE_DIR=/var/cache/restic`, else restic fails without a cache.
- `use_trash = false`: deleted packs go away at once instead of filling the Drive trash (trash counts against the quota).
- The Drive quota is shared with Gmail and Photos: a full quota stops backups and incoming mail.
- Google allows ~750 GB/day of uploads; above it uploads fail for 24 h. `RCLONE_BWLIMIT=8.5M` (~730 GB/day) keeps the first upload of a large host under the cap (it takes days); later runs are incremental.
- The restic password is needed for any restore: keep a copy outside the homelab (Vaultwarden runs in the cluster that is being backed up).
- Emergency restore without the OAuth client: download the `restic/<hostname>` folder from the Drive web UI and run `restic -r /path/to/folder restore ...`.

## Restore
```sh
. /opt/restic/env.sh
restic snapshots
restic find 'IMG_2024*'
restic ls latest /mnt/cloud/some/dir
restic dump latest /mnt/cloud/some/file.pdf > file.pdf
restic restore latest --target /tmp/restore --include /mnt/cloud/some/dir
restic mount /mnt/restic   # browse all snapshots
```

## OPNsense config (`opnsense_backup` role, nas-1)
- `opnsense-backup.timer` (02:30, before restic) downloads the newest config via `GET /api/core/backup/download/this` into `/mnt/backup/opnsense/config-<date>.xml`, only when it changed; copies older than 365 days are pruned (the newest always stays). `/mnt/backup` is encrypted (hdd1) and in restic scope → off-site.
- Connects to `opnsense.drik.it` on its LAN address 192.168.3.1 (`--resolve`, Let's Encrypt cert verified); SERV may reach LAN (rule "Allow access from SERV to LAN"). The GUI listens on LAN only. If the GUI moves (e.g. to MGMT), change `opnsense_backup_ip`.
- API user `backup` with only "Diagnostics: Configuration History"; key + secret in Bitwarden `group_vars_all`: `opnsense_backup_api_key`, `opnsense_backup_api_secret`.
- The file is plain `config.xml` with secrets: keep it root-only, never copy it unencrypted elsewhere.
- Restore: System > Configuration > Backups > Restore, upload the XML (fresh install: console option 13 or the same page after the setup wizard).
- Check: `systemctl start opnsense-backup; ls -l /mnt/backup/opnsense`.
