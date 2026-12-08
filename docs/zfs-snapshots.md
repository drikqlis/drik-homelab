# ZFS snapshots and PVC replication

## How it works
- `localpv-nvme` PVCs are datasets under `nvme1/kube-nvme` on kube-4 and kube-5 (zfs-localpv).
- sanoid (`ansible/roles/sanoid`) snapshots them with template `kube`: 6 hourly, 7 daily. Short on purpose: snapshots pin space inside the pool.
- syncoid (`syncoid.sh.j2`, timer per host: `sanoid_syncoid_run_hour`) replicates those snapshots to nas-1 `hdd1/backup/<host>` with `--recursive --no-sync-snap`. No syncoid-owned snapshots.
- nas-1 prunes what it receives with template `backup`: 24 hourly, 90 daily, no own snapshots. Long history lives here.
- The syncoid unit fails when syncoid fails (`systemctl status syncoid`, `journalctl -u syncoid`).

## Space
- The system disks of kube-4 and kube-5 (`arch`) hold the container images, so every updated image stays on disk until its last snapshot is gone. Template `kube-root` keeps only 6 hourly, 3 daily. Below 15 % free the kubelet deletes unused images, then evicts pods.
- Volumes outlive their PVC (`reclaimPolicy: Retain`, all storage classes): the PV stays as Released. To delete the data too: `kubectl patch pv <pv> -p '{"spec":{"persistentVolumeReclaimPolicy":"Delete"}}'`.
- StorageClass `quotatype: refquota`: a PVC's size limits its live data only; snapshots don't count against it.
  - Volumes created before the change got `refquota=<size> quota=none` set by hand. zfs-localpv sets `quota` again when a PVC is **resized**: after a resize run `zfs set refquota=<new size> quota=none nvme1/kube-nvme/<pv>`.
- Where the space goes: `zfs list -o name,used,usedbysnapshots,referenced -r nvme1/kube-nvme`.

## Rules
- Don't delete snapshots by hand to free space: the replication only needs the newest snapshot that is already on nas-1, but deleting it breaks the chain ("Cowardly refusing to destroy your existing target"). Lower the `kube` template retention in ansible instead.
- Replication must succeed at least once within the source's daily retention (7 days), else the chain breaks and needs a re-seed.
- A PVC created between the hourly snapshot and the syncoid run has no snapshot yet; that night's run can report it. It's picked up the next night.

## Re-seed after a broken chain
1. On nas-1: `zfs rename hdd1/backup/<host> hdd1/backup/<host>-old-<date>` (keep the old copy until the new one is verified).
2. On the source: `systemctl start syncoid` (full send), watch `journalctl -fu syncoid`.
3. Check `zfs list -t snapshot -r hdd1/backup/<host>` on nas-1, then destroy the old copy when no longer needed.

## Restore a PVC (from nas-1)
1. Scale the app to 0.
2. On nas-1: `zfs list -t snapshot -r hdd1/backup/<host>/<pv>`, pick a snapshot.
3. Copy back with `zfs send` → `zfs receive` into a new dataset on the source host, swap it with the PV's dataset (rename), scale up. Or for single files: clone the snapshot on nas-1 and copy the files.
