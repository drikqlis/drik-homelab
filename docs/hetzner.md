# Hetzner Cloud

`opentofu/hetzner`: servers, primary IP, firewalls, rDNS. Token: `TF_VAR_hcloud_token` (not in tfvars).

| Server | Type | Role |
|---|---|---|
| vps-1 | cx32 | mailcow (until mail-1 takes over, then its primary IP moves) |
| mail-1 | cx33 | mailcow replacement |
| bao-1 | cx23 | off-site OpenBao node |

## Firewalls
- `unlock_firewall`: ping + tcp 22 from `ssh_source_ips` (initramfs SSH unlock, install ISO). Permanent.
- `setup_firewall`: tcp `ssh_port` from `ssh_source_ips`, only until WireGuard to OPNsense is up; afterwards sshd listens on the tunnel only.
- `mail_firewall`: public mail/web ports.

## Gotchas
- x86 Cloud servers boot legacy BIOS (no UEFI, Secure Boot, TPM): GRUB, `mbr_partition_suffix` (BIOS boot partition).
- cx types are often out of stock; the API accepts a create the moment capacity appears. Primary IPs are bound to a location (move only within hel1).
- Importing an existing server: the provider powers it on when it syncs `public_net`.

## Install Arch on a new server
1. `iso` set on the server (Arch ISO from Hetzner's list), `tofu apply`, boot (it boots the ISO while attached).
2. Hetzner console: `passwd` for root on the ISO, or put a key in `/root/.ssh/authorized_keys`.
3. `cd ansible && printf '[install_medium]\n<host>\n' > /tmp/install.ini`
4. `uv run ansible-playbook install.yml -i inventory -i /tmp/install.ini -l <host> -e ansible_port=22 -e ansible_user=root -e ansible_host=<public IP>`
5. Remove `iso`, `tofu apply`, reboot; unlock the root pool on the Hetzner console.
