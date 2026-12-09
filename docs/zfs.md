# ZFS role: pools, datasets, properties

## Packages
- ZFS is not in the Arch repos (CDDL). All packages are ours, built from AUR PKGBUILDs into `[aur]` (aur.drik.it) by aurutils; the nightly `aur sync -u` follows AUR updates.
- Servers (linux-lts: bm, VMs, vps-1): stable `zfs-dkms` + `zfs-utils` (AUR zfs-utils/zfs-dkms: OpenZFS release tarball, checksums + OpenZFS release key signatures in the PKGBUILD). PCs (newest kernel): `zfs-dkms-git` + `zfs-utils-git`. Chosen by `installation_kernel_version` (`zfs_packages`).
- Built against OpenSSL 4 since 2.4.5 (2026-12): `openssl-3` (libcrypto.so.3 for zfs 2.4.0) is no longer installed; remove it once a host runs 2.4.5 (`pacman -Qi openssl-3`: Required By none).
- A new zfs-dkms only builds the module; it loads after a reboot. Before rebooting a host: `dkms status` shows zfs built for the running kernel, `lsinitcpio /boot/initramfs-linux-lts.img | grep -E 'zfs.ko|bin/zpool'`.
- Without the cluster (aur.drik.it down): each host keeps its installed packages in `/var/cache/pacman/pkg`; the repo files sit on nas-1 (`/mnt/kube-hdd/pvc-cdfebc46-ffa4-4a72-8f03-9626624672e0/`); or build on an Arch PC: `git clone https://aur.archlinux.org/zfs-utils.git` (and zfs-dkms), `makepkg -s`, copy, `pacman -U`.
- Install from a stock Arch ISO of any age (`install.yml`, `installation_install_zfs_on_archiso: true`, default): current mirror (`installation_mirror`) + `archlinux-keyring`, the live system upgraded except `linux`/`linux-firmware*`, headers for the running ISO kernel from archive.archlinux.org (`pacman -U`, signature checked), then zfs from `[aur]` builds via DKMS and loads; pacstrap installs current packages. Cowspace 75 % of RAM (the upgrade lives in RAM). A custom ISO with ZFS built in: set it `false` (then only the keyring is updated; the ISO should be current).
- 2026-11-25 to 12-06 `[aur]` held only the git packages; servers stayed on 2.4.0 + openssl-3. archzfs (archzfs.com, later GitHub) is not used.

## Pools and datasets

- Pools and datasets: `zfs_zpools` in host_vars (`ansible/roles/zfs`), applied with `-t zfs -e zfs_configure=true`.
- Root pool tuning & extra datasets (post-install, e.g. `mk-x870` models/KV caches): `zfs_modprobe_options` (`/etc/modprobe.d/zfs.conf` + initramfs rebuild; takes effect after reboot or writing `/sys/module/zfs/parameters/<param>`), `zfs_root_pool_properties`, and `zfs_root_datasets` (supports `encryption: false` for unencrypted children under an encrypted root pool, `owner`/`group`/`mode`, and `snapshots_enabled: false` for sanoid; refuses to create over a non-empty mountpoint or mismatch encryption), also applied with `-t zfs -e zfs_configure=true`.
- Pool root properties: `zfs_default_pool_properties` (role defaults) merged with the pool's `properties:` dict. No `recordsize` default (ZFS default 128K): set it per pool or dataset (nas-1 `hdd1` 1M for media, bm `nvme2/vm` 16K for VM images). `dnodesize=auto` (data pools aren't booted by GRUB). Dataset properties: the dataset's `properties:` dict; datasets without it inherit.
- Used at creation (`-O`/`-o`) and applied to existing pools/datasets on every run (`community.general.zfs`). Creation-only properties (normalization, encryption, keyformat, ...) pass while their value matches; changing one fails the run (needs a new dataset). Pool encryption: `encryption` flag (passphrase prompt); dataset encryption: `encryption`/`keyformat`/`keylocation` in `properties` (a key file under `/etc/zfs/keys/zfs.key` is written when a dataset has `encryption`).
- Changed `recordsize`/`compression` only affect new writes: rewrite or copy data to apply them to existing files.
- Values are compared in `zfs get -p` form: `recordsize` in bytes (`"16384"` = 16K), `acltype: posix` (not posixacl).
- Removing a property from the dict does not reset it on existing datasets (`zfs inherit` by hand).
- Scrub and trim timers for every imported pool (`-t zfs_maintenance`, `zfs_maintenance_enabled` on bm + VMs): scrub weekly for pools with `raid`, monthly otherwise; `zfs-trim-monthly@<pool>.timer` except pools with `trim: false` (HDD pools: nas-1 `hdd1`) (both timers from zfs-utils).
- VM image datasets: `primarycache=metadata` (guests cache their own data).
