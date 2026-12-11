# DNS (Cloudflare)

`opentofu/cloudflare`: zone drik.it at Cloudflare (registrar: OVH; Cloudflare Registrar has no .it). Names pointing home: `home_names` in OpenBao. Token (user token `opentofu-dns`: Zone Read + DNS Edit, drik.it only, home IP only): OpenBao `kv/opentofu/cloudflare/provider`; home and mail IPs: `kv/opentofu/cloudflare/variables`. State local like the other folders.

- Not managed here: `_acme-challenge.*` TXT (cert-manager creates and deletes them, DNS-01). No record goes through Cloudflare's proxy.
- Mail: MX `mail.drik.it`; SPF `mx -all`; DKIM selector `dkim` (key from mailcow); DMARC `p=reject` and TLS-RPT, reports to aliases `dmarc@` / `tlsrpt@` → mailbox `reports@drik.it`; SRV only for the implicit-TLS ports (IMAP 993, submission 465) plus autodiscover and CalDAV/CardDAV.
- CAA `letsencrypt.org` (cert-manager and mailcow). The other CAs seen publicly are added by Cloudflare's Universal SSL.
- New record: add it to `main.tf`, `tofu plan`, PR. An existing record created by hand: `tofu import 'cloudflare_dns_record.<name>' <zone id>/<record id>` (IDs: Cloudflare API `GET /zones/<zone>/dns_records`).
- MTA-STS: `_mta-sts` TXT (id: bump on each policy change) + `mta-sts.drik.it` → mail.drik.it, policy served by mailcow ([mail.md](mail.md)). Later: DNSSEC (Cloudflare + DS at OVH), then DANE.
