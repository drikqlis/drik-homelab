# ZFS datasets for VM images (bm-1, bm-2)

VM disks are raw files in `nvme2/vm/<vm>` (`/mnt/vm/<vm>/<vm>.img`). The old `nvme2/vm-nvme/<vm>` datasets are being replaced; remove them from host_vars once destroyed.

## Properties
- `nvme2/vm` is encrypted (aes-256-gcm) with the same passphrase as the bm root (`crypt_passphrase`), from the key file `/etc/zfs/keys/zfs.key` on the bm's encrypted root pool; `zfs-load-key.service` loads it at boot. Children inherit the encryption. Key file broken: `zfs load-key -L prompt nvme2/vm`, then `zfs mount -a`.
- `recordsize=16K` on `nvme2/vm`, inherited by the VM datasets (datasets without `recordsize` in host_vars inherit from their parent). Compression off: guests compress and encrypt inside their own ZFS pools, the host only sees incompressible data.
- Why 16K: with the old `recordsize=1M` every small sync write from a guest rewrote a whole 1 MB record. Guests wrote ~2 MB/s, the NVMe ~29 MB/s; bm-2's Samsung 980 reached 183% rated wear.
- `recordsize` and encryption apply to new writes / new datasets only: images must be copied into the new datasets.
- VMs listed in `kvm_autostart_vms` (host_vars) start with libvirt.

## Move a VM into its new dataset (one VM at a time)
```
virsh shutdown kube-2
virsh domstate kube-2
cp --sparse=always /mnt/vm-nvme/kube-2/kube-2.img /mnt/vm/kube-2/kube-2.img
virsh dumpxml --inactive kube-2 > /root/kube-2.xml
sed -i 's#/mnt/vm-nvme/kube-2/#/mnt/vm/kube-2/#' /root/kube-2.xml
virsh define /root/kube-2.xml
virsh start kube-2
```
- Wait for `shut off` before copying. Control-plane VMs (kube-1..3): check etcd health before the next one.
- Then, with the image on encrypted storage: `-t zfs_unlock -l <vm>` (docs/zfs-unlock.md), reboot the VM, it must come up without a prompt.
- Old datasets stay until all VMs run from the new ones (rollback = old path in the XML).

## New VM
VM definitions are not in code yet (Everything-as-code task). A new VM needs:
- dataset `vm/<vm>` in the bm host_vars (inherits encryption + 16K), disk `/mnt/vm/<vm>/<vm>.img` (raw, `discard='unmap'`)
- firmware `OVMF_CODE.secboot.4m.fd` (Secure Boot), TPM `tpm-crb` emulator 2.0
- the VM in inventory group `vm` and in `kvm_autostart_vms`
- install with `install.yml` as usual (root pool prompts), enroll Secure Boot keys, then `configure.yml`: `zfs_unlock` seals the passphrase in the vTPM. If PCR 7 changes later (Secure Boot keys), the next `-t zfs_unlock` run re-seals.

## Wear
- `smartctl -a /dev/nvme1n1`: `Percentage Used`, `Available Spare`, `Media and Data Integrity Errors`. smartd logs changes (docs/smart.md).
- Write rate: `zpool iostat nvme2 60 2` vs guest writes `virsh domblkstat <vm>`.
