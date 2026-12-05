# ZFS unlock at boot

Goal: after a power outage only the bare-metal hosts need a passphrase; everything else unlocks itself. One passphrase everywhere (`crypt_passphrase`), so any prompt fallback takes the one you know.

| Host | Pools | Unlock |
|---|---|---|
| bm-1, bm-2 | `arch` | passphrase at boot (SSH unlock in initramfs: planned) |
| bm-1, bm-2 | `nvme2/vm` (VM images) | key file `/etc/zfs/keys/zfs.key` on the bm root pool (docs/zfs-vm-images.md) |
| kube-1..5, nas-1 | `arch`, kube-4/5 `nvme1`, nas-1 `hdd1` | key file `/etc/zfs/keys/zfs.key`, role `zfs_unlock` |

## Role `zfs_unlock` (group `vm`, `zfs_unlock_enabled`)
- Checks the passphrase (`crypt_passphrase`) against each pool in `zfs_unlock_pools` (`zfs load-key -n`), writes it to `/etc/zfs/keys/zfs.key` (0400), sets `keylocation=file:///etc/zfs/keys/zfs.key`, adds the file to `FILES=` in mkinitcpio.conf, rebuilds the initramfs.
- `keyformat` stays `passphrase`: if the file fails, the initramfs zfs hook falls back to the prompt.
- The key ends up in the guest initramfs on its unencrypted ESP. That is only safe because the whole VM image sits on the encrypted `nvme2/vm` dataset: apply the role to a VM only after its image moved there.
- Apply: `ansible-playbook configure.yml -l kube-2 -t zfs_unlock -vD`, then reboot the VM.

## What it protects
- Disks leaving the house (RMA, disposal, a stolen disk). A stolen whole bm still needs its passphrase. Nothing protects a running system.
