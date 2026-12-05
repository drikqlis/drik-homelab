# ZFS unlock at boot

Goal: after a power outage only the bare-metal hosts need a passphrase; everything else unlocks itself. One passphrase everywhere (`crypt_passphrase`), so any prompt fallback takes the one you know.

| Host | Pools | Unlock |
|---|---|---|
| bm-1, bm-2 | `arch` | passphrase at boot: console or SSH (role `ssh_unlock`) |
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
- Initramfs gets `netconf` + `arp-announce` + `tinyssh` inserted before `zfs` (drop-in `/etc/mkinitcpio.conf.d/ssh-unlock.conf`), static IP on one NIC (`ssh_unlock_interface`: bm-1 eno3, bm-2 eno2: the NIC that is the active bond slave) via `/etc/cmdline.d/ssh-unlock.conf`, NIC driver added to MODULES, udev `75-net-description.rules` (net_id) + `80-net-setup-link.rules` + `99-default.link` added so the NIC gets its `eno*` name in the initramfs (without them it is still `eth*` there and `ipconfig` fails: seen on bm-1 2026-12-05).
- `arp-announce` pings the gateway right after netconf: the running system answers with the bridge MAC (br0), so without it the router keeps the old ARP entry and SSH times out until it expires (up to 20 min on OPNsense).
- Keys: `ssh_pub_keys` → `/etc/tinyssh/root_key`; host key converted from `/etc/ssh/ssh_host_ed25519_key` (same fingerprint as the running host).
- Unlock: `ssh -t root@<bm> /usr/local/bin/zfs-unlock` (`zfs load-key -a`, then kills the waiting console prompt so boot continues). The console prompt keeps working in parallel.
- LAN only; nothing is sent out (no Mullvad in the initramfs).

## Boot config on running hosts
- `HOOKS`, `MODULES` in `/etc/mkinitcpio.conf`, the kernel preset (UKI) and `/etc/cmdline.d/arch.conf` come from the installation role vars (`installation_mkinitcpio_hooks`, `installation_mkinicpio_modules` + detected TPM driver, `installation_kernel_cmdline`). Same tasks at install (`/mnt`) and on running hosts: `-t boot` (`boot_configure_enabled`: bm + VMs), initramfs rebuilt on change.
- Drop-ins only insert their hooks before `zfs` (they never replace the list), so they combine and follow install changes.
- The preset must not set `ALL_config`: with a config given (`-c` or preset) mkinitcpio ignores `/etc/mkinitcpio.conf.d/`.

## Secure Boot on VMs
- VMs enroll only our own sbctl keys (`installation_secure_boot_microsoft_keys: false` in group `vm`): OVMF has its own virtio/NVMe drivers, no Microsoft-signed option ROMs needed. Real hardware keeps the Microsoft keys (GPU/NIC option ROMs).
- Existing VM to own keys only: `virsh start --reset-nvram <vm>` (firmware back to Setup Mode, boots `EFI/BOOT/BOOTX64.EFI`), then in the VM `sbctl enroll-keys`, reboot. Seal the TPM only after a boot with Secure Boot on (PCR 7 differs in Setup Mode).
- All hosts boot UKIs (`/efi/EFI/Linux/arch-<kernel>.efi`, systemd-boot picks them up); the kernel command line is `/etc/cmdline.d/*.conf`. bm-1/bm-2 moved from loader entries + separate initramfs to UKI on 2026-12-05: the role removes the old entries and images (ESP is 510 MB, the fallback UKI ~245 MB).
