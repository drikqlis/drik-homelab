# Mail (mailcow)

mailcow on mail-1 (Hetzner cx33, hel1) at mail.drik.it; vps-1 until the move (Homelab task 40). Role `ansible/roles/mailcow`, host settings `ansible/host_vars/mail-1.yml`, DNS `opentofu/cloudflare` ([dns.md](dns.md)), server and firewall `opentofu/hetzner` ([hetzner.md](hetzner.md)).

- mailcow serves 80/443 itself and gets its certificate with its own ACME (HTTP-01): no host nginx/certbot (`mailcow_host_nginx: false`). Names: mail.drik.it, autodiscover/autoconfig, mta-sts.drik.it (`ADDITIONAL_SAN`).
- Ports open (Hetzner `mail_firewall`): 25 (incoming mail), 465 (sending, TLS), 993 (IMAP, TLS), 80/443. No POP3, no 143/587, no ManageSieve.
- Mail apps log in with app passwords (one per device, IMAP/SMTP/DAV only); web login with mailcow's 2FA.
- Brute-force blocker (netfilter-mailcow) set through the API (`mailcow_fail2ban`): 5 failures in 24 h ban the address for 24 h, growing to a week; home IP never banned. API key: OpenBao `kv/ansible/host_vars/mail-1` `mailcow_api_key`, API only from localhost.
- Post-quantum key exchange (X25519MLKEM768) on 25, 465, 993; 443 (web only) stays classic: mailcow's nginx template fixes `ssl_ecdh_curve`. Postfix: post-quantum first (`tls_eecdh_auto_curves`, `mailcow_postfix_extra` → `data/conf/postfix/extra.cf`).
- MTA-STS: mailcow serves the policy from its database (`mta-sts.php`), set by the role through the API (`mailcow_mta_sts`: mode testing; set enforce after a few clean weeks of TLS-RPT reports, then bump the `_mta-sts` id in DNS). Reports (DMARC, TLS-RPT) go to reports@drik.it.
- Backups: restic nightly 01:00 to `gdrive:restic/mail-1` with `/opt/mailcow-dockerized`, `/var/lib/docker/volumes` and `/opt/mailcow-backup`; before it `mailcow-dump` writes a consistent `mysql.sql.gz` (`restic_pre_backup`). Restore: files from restic, then `gunzip -c mysql.sql.gz | docker compose exec -T mysql-mailcow mysql -uroot -p"$DBROOT"` (DBROOT from `mailcow.conf`).
- Logs: Docker logs to the journal, fetched by bm-1 into VictoriaLogs (`_HOSTNAME:mail-1`). Checks from outside: Gatus on mail-1 ([monitoring.md](monitoring.md)).
