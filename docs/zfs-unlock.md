# ZFS unlock at boot

Goal: after a power outage only the bare-metal hosts need a passphrase; everything else unlocks itself. One passphrase everywhere (`crypt_passphrase`), so any prompt fallback takes the one you know.

| Host | Pools | Unlock |
|---|---|---|
| bm-1, bm-2 | `arch` | passphrase at boot (SSH unlock in initramfs: planned) |
| bm-1, bm-2 | `nvme2/vm` (VM images) | key file `/etc/zfs/keys/zfs.key` on the bm root pool (docs/zfs-vm-images.md) |
| kube-1..5, nas-1 | `arch` | passphrase sealed in the vTPM (PCR 7), role `zfs_unlock` |
| kube-4/5, nas-1 | `nvme1`, `hdd1` | key file on the guest's encrypted root |

## Role `zfs_unlock` (group `vm`, `zfs_unlock_enabled`)
- `tasks/key.yml` (also used by the zfs role for encrypted datasets on bm): checks the passphrase (`crypt_passphrase`) against every encryption root on the host (`zfs load-key -n`), writes it to `/etc/zfs/keys/zfs.key` (0400) on the encrypted root.
- `tasks/main.yml` (guests): every encryption root → `keylocation=file:///etc/zfs/keys/zfs.key`; passphrase sealed in the VM's vTPM at persistent handle `0x81000100`, policy PCR 7 (Secure Boot state: own keys via sbctl, stable across kernel updates); initcpio hook `zfs-tpm` (before `zfs`, drop-in `/etc/mkinitcpio.conf.d/zfs-tpm.conf`) unseals it into `/etc/zfs/keys/zfs.key` in the initramfs.
- The key is never in the initramfs or on the ESP. Data pools (kube-4/5 `nvme1`, nas-1 `hdd1`) load from the key file on the root pool (`zfs-load-key.service`).
- Unseal fails (TPM state lost, Secure Boot keys changed): the zfs hook waits 10 s, then prompts for the passphrase (`keyformat` stays passphrase). Re-seal after boot: `zfs-tpm-seal` (check: `zfs-tpm-seal --check`), or rerun the role.
- vTPM state: bm `/var/lib/libvirt/swtpm/<uuid>` (bm encrypted root), not with the VM image.
- Apply only after the VM image moved to `nvme2/vm`: `ansible-playbook configure.yml -l kube-2 -t zfs_unlock -vD`, then reboot the VM.

## What it protects
- Disks leaving the house (RMA, disposal, a stolen disk) and copies of VM images: without the vTPM state a copy only offers the passphrase prompt. A stolen whole bm still needs its passphrase. Nothing protects a running system.
- The passphrase is the one secret behind everything: keep it long.
