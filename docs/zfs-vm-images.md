# ZFS datasets for VM images (bm-1, bm-2)

VM disks are raw files in `nvme2/vm-nvme/<vm>` (`/mnt/vm-nvme/<vm>/<vm>.img`).

## Properties
- `recordsize=16K` per dataset (`set_properties` in host_vars; in bytes so the check stays idempotent), `compression=zstd-1` on the pool (`compression` of the zpool entry, inherited). Both applied by the zfs role with `community.general.zfs`, also on existing pools.
- Why: with the old `recordsize=1M` every small sync write from a guest rewrote a whole 1 MB record. Guests wrote ~2 MB/s, the NVMe ~29 MB/s; bm-2's Samsung 980 reached 183% rated wear.
- A new recordsize applies to new writes only. Existing images keep 1M records until rewritten.

## Rewrite an image (one VM at a time)
```
virsh shutdown kube-2
virsh domstate kube-2
cd /mnt/vm-nvme/kube-2
cp -p --sparse=always kube-2.img kube-2.img.new && mv kube-2.img.new kube-2.img
virsh start kube-2
```
- Wait for `shut off` before copying. Control-plane VMs (kube-1..3): one at a time, check etcd health before the next.
- Old blocks stay pinned by sanoid snapshots until those expire (14 days): needs free space of about the image size meanwhile.
- Check the write rate: `zpool iostat nvme2 60 2` vs guest writes `virsh domblkstat <vm>`.

## Wear
- `smartctl -a /dev/nvme1n1`: `Percentage Used`, `Available Spare`, `Media and Data Integrity Errors`. smartd logs changes (docs/smart.md).
