# ZFS role: pools, datasets, properties

- Pools and datasets: `zfs_zpools` in host_vars (`ansible/roles/zfs`), applied with `-t zfs -e zfs_configure=true`.
- Pool root properties: `zfs_default_pool_properties` (role defaults) merged with the pool's `properties:` dict. No `recordsize` default (ZFS default 128K): set it per pool or dataset (nas-1 `hdd1` 1M for media, bm `nvme2/vm` 16K for VM images). `dnodesize=auto` (data pools aren't booted by GRUB). Dataset properties: the dataset's `properties:` dict; datasets without it inherit.
- Used at creation (`-O`/`-o`) and applied to existing pools/datasets on every run (`community.general.zfs`). Creation-only properties (normalization, encryption, keyformat, ...) pass while their value matches; changing one fails the run (needs a new dataset). Pool encryption: `encryption` flag (passphrase prompt); dataset encryption: `encryption`/`keyformat`/`keylocation` in `properties` (a key file under `/etc/zfs/keys/zfs.key` is written when a dataset has `encryption`).
- Changed `recordsize`/`compression` only affect new writes: rewrite or copy data to apply them to existing files.
- Values are compared in `zfs get -p` form: `recordsize` in bytes (`"16384"` = 16K), `acltype: posix` (not posixacl).
- Removing a property from the dict does not reset it on existing datasets (`zfs inherit` by hand).
- Scrub and trim timers for every imported pool (`-t zfs_maintenance`, `zfs_maintenance_enabled` on bm + VMs): scrub weekly for pools with `raid`, monthly otherwise; `zfs-trim-monthly@<pool>.timer` except pools with `trim: false` (HDD pools: nas-1 `hdd1`) (both timers from zfs-utils; every enabled old custom `zfs-trim@` timer is disabled and the units removed by the role).
- VM image datasets: `primarycache=metadata` (guests cache their own data).
