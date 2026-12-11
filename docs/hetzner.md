# Hetzner Cloud

`opentofu/hetzner`: servers, primary IP, firewalls, rDNS. Token and private values: OpenBao ([openbao.md](openbao.md)).

| Server | Type | Role |
|---|---|---|
| vps-1 | cx32 | old mailcow; off after the move, without IP, deleted a few days later |
| mail-1 | cx33 | mailcow ([mail.md](mail.md)), outside alarm; has the primary IP `vps_1_primary_ip` (rDNS mail.drik.it on the IP) |
| bao-1 | cx23 | unused |

## Firewalls
- `unlock_firewall`: ping + tcp 22 from `ssh_source_ips` (initramfs SSH unlock, install ISO). Nothing listens on 22 once the server has booted.
- `mail_firewall` (mail-1): 80, 443, 25 (incoming mail), 465 (submission, TLS), 993 (IMAP, TLS) only. vps-1 keeps its old `vps_1_firewall` until the move.

## Gotchas
- x86 Cloud servers boot legacy BIOS (no UEFI, Secure Boot, TPM): GRUB, `mbr_partition_suffix` (BIOS boot partition).
- cx types are often out of stock; the API accepts a create the moment capacity appears. Primary IPs are bound to a location (move only within hel1).
- Importing an existing server: the provider powers it on when it syncs `public_net`.

## Install Arch on a new server
1. `iso` set on the server (Arch ISO from Hetzner's list), `tofu apply`; it boots the ISO while attached. The project SSH key works for root on the ISO.
2. Temporarily allow the host's `ansible_port` from `ssh_source_ips` in the Hetzner firewall (install and first configure run). On the ISO: `hostnamectl hostname archiso` (cloud-init renames it, the role refuses other names) and a second sshd on the host's `ansible_port`: `/usr/bin/sshd -p <port>` (the role writes `ansible_port` into the installed sshd config, so do not override it). The live upgrade replaces sshd: before a rerun, kill and start it again.
3. 4 GB RAM or less (the live system is in RAM): compressed swap, otherwise the ZFS module build is killed.
   ```
   modprobe zram && echo zstd > /sys/block/zram0/comp_algorithm && echo 6G > /sys/block/zram0/disksize
   mkswap /dev/zram0 && swapon -p 100 /dev/zram0 && sysctl vm.swappiness=180
   ```
   If the RAM disk (`/run/archiso/cowspace`) still fills up: empty `/var/cache/pacman/pkg` and rerun.
4. From `ansible/`, with the host in a throwaway `install_medium` group:
   ```
   printf '[install_medium]\n<host>\n' > /tmp/install.ini
   ansible-playbook install.yml -i inventory -i /tmp/install.ini -l <host> -e ansible_user=root -e installation_reboot_after_install=false
   ```
5. Remove `iso`, `tofu apply` (the provider detaches it and resets the server; attaching resets too); unlock the root pool on the Hetzner console.

## WireGuard to home
Role `wireguard` (`wireguard_enabled`, bao-1 + mail-1): the server connects out to OPNsense (interface HET), so Hetzner needs no inbound rule. The private key is generated on the host and stays there; the role prints the public key for the OPNsense peer. `wireguard-reresolve.timer` follows home IP changes. `wireguard_preshared_key` (OpenBao; the same key on the OPNsense peer) makes the tunnel post-quantum safe: set it on both ends in one go, a mismatch cuts the tunnel and with it SSH. OPNsense blocks everything from the tunnel into the home network.

SSH: `ssh_listen_address` (role `ssh`) binds sshd to the tunnel address (`ip_nonlocal_bind`, so it also starts without the tunnel); `ansible_host` is the tunnel IP. Tunnel down: log in on the Hetzner console. New server: first `configure.yml` run over the public IP with `-e ansible_host=<public IP> -e ssh_listen_address=`, add the OPNsense peer, then run again normally.

## Unlock at boot
Role `ssh_unlock` with `ssh_unlock_dhcp` (docs/zfs-unlock.md): `ssh -t root@<public IP>` from home, or the Hetzner console. Port 22 and its host key are only the unlock prompt's.
