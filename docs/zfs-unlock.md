# ZFS unlock at boot

Goal: after a power outage only the bare-metal hosts need a passphrase; everything else unlocks itself. One passphrase everywhere (`crypt_passphrase`), so any prompt fallback takes the one you know.

| Host | Pools | Unlock |
|---|---|---|
| bm-1, bm-2 | `arch` | passphrase at boot: console or SSH (role `ssh_unlock`) |
| bao-1, mail-1 | `arch` | passphrase at boot: Hetzner console or SSH (role `ssh_unlock`, DHCP) |
| bm-1, bm-2 | `nvme2/vm` (VM images) | key file `/etc/zfs/keys/zfs.key` on the bm root pool (docs/zfs-vm-images.md) |
| kube-1..5, nas-1 | `arch` | passphrase sealed in the vTPM (PCR 7), role `zfs_unlock` |
| kube-4/5, nas-1 | `nvme1`, `hdd1` | key file on the guest's encrypted root |

## Role `zfs_unlock` (group `vm`, `zfs_unlock_enabled`)
- `tasks/key.yml` (also used by the zfs role for encrypted datasets on bm): checks the passphrase (`crypt_passphrase`) against every encryption root on the host (`zfs load-key -n`), writes it to `/etc/zfs/keys/zfs.key` (0400) on the encrypted root.
- `tasks/main.yml` (guests): every encryption root → `keylocation=file:///etc/zfs/keys/zfs.key`; passphrase sealed in the VM's vTPM at persistent handle `0x81000100`, policy PCR 7 (Secure Boot state: own keys via sbctl, stable across kernel updates); initcpio hook `zfs-tpm` (inserted before `zfs` by the drop-in `/etc/mkinitcpio.conf.d/zfs-tpm.conf`) unseals it into `/etc/zfs/keys/zfs.key` in the initramfs.
- The key is never in the initramfs or on the ESP. Data pools (kube-4/5 `nvme1`, nas-1 `hdd1`) load from the key file on the root pool (`zfs-load-key.service`).
- Unseal fails (TPM state lost, Secure Boot keys changed): the zfs hook waits 10 s, then prompts for the passphrase (`keyformat` stays passphrase). Re-seal after boot: `zfs-tpm-seal` (check: `zfs-tpm-seal --check`), or rerun the role.
- vTPM state: bm `/var/lib/libvirt/swtpm/<uuid>` (bm encrypted root), not with the VM image.
- Apply only after the VM image moved to `nvme2/vm`: `ansible-playbook configure.yml -l kube-2 -t zfs_unlock -vD`, then reboot the VM.

## What it protects
- Disks leaving the house (RMA, disposal, a stolen disk) and copies of VM images: without the vTPM state a copy only offers the passphrase prompt. A stolen whole bm still needs its passphrase. Nothing protects a running system.
- The passphrase is the one secret behind everything: keep it long.

## SSH unlock on bm (role `ssh_unlock`, group `baremetal`)
- Initramfs gets `ssh-net` + `tinyssh` + `zfsencryptssh` inserted before `zfs` (drop-in `/etc/mkinitcpio.conf.d/ssh-unlock.conf`).
- `ssh-net` (own hook): static IP from `ip=` in `/etc/cmdline.d/ssh-unlock.conf` (no device field) on the first port with a link (waits up to 20 s), takes the other ports down (otherwise all of them answer ARP for the IP), then pings the gateway once a second until it answers (max 60 s, logs the time to kmsg). That ping is what makes the router learn the port's MAC: the running system uses the bridge MAC, and the router keeps the old entry for 20 min. The switch passes traffic only ~10 s after link-up, so a few early pings get lost. Cleanup stops the ping loop and flushes the ports before switch-root.
- No udev naming in the initramfs (ports are `eth*` there; `ssh-net` doesn't need names). NIC drivers come in via the tinyssh hook (`add_checked_modules /drivers/net/`).
- Needs plain switch ports: with a static LAG the switch sends to any member and the initramfs port misses it (bm LAGs on the TP-Link removed 2026-12-05; bond is `active-backup`, any single cable works).
- Link comes up ~13 s after the tg3 driver loads (Dell BCM5720): `ssh-net` waits up to 20 s for a carrier.
- Keys: `ssh_pub_keys` → `/etc/tinyssh/root_key`; host key converted from `/etc/ssh/ssh_host_ed25519_key` (same fingerprint as the running host).
- `zfsencryptssh` (from zfs-utils) writes `/etc/passwd` with root's shell `/bin/zfsdecrypt_shell`: logging in asks for the passphrase (`zfs_decrypt_fs` from the zfs hook) and kills the waiting console prompt so boot continues. Without a passwd tinysshd logs "account root: not exist".
- Unlock: `unlock` / `unlock bm-1` (bash function on mk-x870) = `ssh -t root@<bm>`, about 25 s after the prompt shows (link + ARP). The console prompt keeps working in parallel.
- LAN only; nothing is sent out (no Mullvad in the initramfs).
- Cloud servers (`ssh_unlock_dhcp: true`, docs/hetzner.md): `ssh-net` gets the address by DHCP (busybox `udhcpc`, on-link route to the gateway for Hetzner's /32), no kernel parameter, so it works with GRUB too. Own tinyssh host key: the boot partition is not encrypted.

## Boot config on running hosts
- `HOOKS`, `MODULES` in `/etc/mkinitcpio.conf`, the kernel preset (UKI) and `/etc/cmdline.d/arch.conf` come from the installation role vars (`installation_mkinitcpio_hooks`, `installation_mkinicpio_modules` + detected TPM driver, `installation_kernel_cmdline`). Same tasks at install (`/mnt`) and on running hosts: `-t boot` (`boot_configure_enabled`: bm + VMs), initramfs rebuilt on change.
- Drop-ins only insert their hooks before `zfs` (they never replace the list), so they combine and follow install changes.
- GRUB + UKI side by side (`installation_grub_enabled` and `installation_uki_enabled`, vps-1 until Hetzner switches it to UEFI): the preset builds the UKI (default only, the ESP is small) and the initramfs images GRUB boots; `bootctl install --no-variables` puts systemd-boot in the ESP fallback path `EFI/BOOT/BOOTX64.EFI`, which UEFI firmware boots without NVRAM entries. After the switch: drop GRUB (`installation_grub_enabled: false`, fallback UKI then comes back).
- The preset must not set `ALL_config`: with a config given (`-c` or preset) mkinitcpio ignores `/etc/mkinitcpio.conf.d/`.

## Secure Boot on VMs
- VMs enroll only our own sbctl keys (`installation_secure_boot_microsoft_keys: false` in group `vm`): OVMF has its own virtio/NVMe drivers, no Microsoft-signed option ROMs needed. Real hardware keeps the Microsoft keys (GPU/NIC option ROMs).
- Existing VM to own keys only: `virsh start --reset-nvram <vm>` (firmware back to Setup Mode, boots `EFI/BOOT/BOOTX64.EFI`), then in the VM `sbctl enroll-keys`, reboot. Seal the TPM only after a boot with Secure Boot on (PCR 7 differs in Setup Mode).
- All hosts boot UKIs (`/efi/EFI/Linux/arch-<kernel>.efi`, systemd-boot picks them up); the kernel command line is `/etc/cmdline.d/*.conf`. bm-1/bm-2 moved from loader entries + separate initramfs to UKI on 2026-12-05: the role removes the old entries and images (ESP is 510 MB, the fallback UKI ~245 MB).
