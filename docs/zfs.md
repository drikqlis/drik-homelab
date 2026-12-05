# ZFS role: pools, datasets, properties

- Pools and datasets: `zfs_zpools` in host_vars (`ansible/roles/zfs`), applied with `-t zfs -e zfs_configure=true`.
- Pool root properties: `zfs_default_pool_properties` (role defaults) merged with the pool's `properties:` dict. Dataset properties: the dataset's `properties:` dict; datasets without it inherit.
- Used at creation (`-O`/`-o`) and applied to existing pools/datasets on every run (`community.general.zfs`), except `zfs_create_only_properties` (normalization, utf8only, casesensitivity). Encryption and `ashift` are creation-only too (`encryption` flag on the pool, `encrypted: true` on a dataset).
- Changed `recordsize`/`compression` only affect new writes: rewrite or copy data to apply them to existing files.
- Values are compared in `zfs get -p` form: write `acltype: posix` (not posixacl); `recordsize` is converted with `human_to_bytes`.
- Removing a property from the dict does not reset it on existing datasets (`zfs inherit` by hand).
