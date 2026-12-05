# Mailcow (vps-1)

- Host `vps-1.drik.it`, mailcow hostname `mail.drik.it`, installed at `/opt/mailcow-dockerized`.
- Ansible: `ansible/roles/mailcow`, `ansible/roles/certbot`, host vars `ansible/host_vars/vps-1.yml`.

## TLS / web
- Host nginx (not mailcow's) serves 80/443 and proxies to mailcow `HTTP_PORT` (8080). Template: `ansible/roles/mailcow/templates/mailcow.conf.j2` -> `/etc/nginx/conf.d/mailcow.conf`.
- Must use `fullchain.pem`, not `cert.pem`: `cert.pem` is leaf-only and strict clients (curl, some mail/EAS clients) fail verification.
- Mailcow runs with `SKIP_LETS_ENCRYPT=y`. Certbot on the host renews; its deploy hook (`ansible/roles/certbot/templates/renew_hook.sh.j2`) copies `fullchain.pem` into `data/assets/ssl/cert.pem` for postfix/dovecot.

## Updating mailcow
```
cd /opt/mailcow-dockerized
zfs snapshot arch/root@pre-mailcow-<date>   # covers /opt and /var/lib/docker/volumes
./update.sh --prefetch                      # pull images while running; re-run if it says _modules updated
./update.sh                                 # answer N to deleting old images (needed for rollback)
```
- Gotcha: Arch `docker-compose` 5.0.0-1 reports version `dev`, which fails update.sh's compose check. Workaround in place: official compose binary at `/root/.docker/cli-plugins/docker-compose` (takes precedence over `/usr/lib/docker/cli-plugins`). Remove it once the Arch package reports a real version.
- Rollback: stop docker, rsync `/opt/mailcow-dockerized` and `/var/lib/docker/volumes` back from `/.zfs/snapshot/<snap>/`, start again. Don't just `git reset`: updates migrate the DB schema.

## Known issues (2026-10-23)
- `netfilter-mailcow` crash-loops (`XTablesError: b'multiport': no such parameter b'dports'`), host uses iptables-legacy. Brute-force banning is not active.
- Borg backup (`/opt/borg/backup.sh`) fails on a stale lock in the storage box repo since at least 2026-07-29.
