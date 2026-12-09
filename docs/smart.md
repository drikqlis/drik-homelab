# SMART (smartd)

Role `ansible/roles/smart`, `smart_enabled: true` on hosts that see real disks: `baremetal` group (bm-1, bm-2: incl. the nas-1 pool disks on bm-2's HBA) and kube-4/kube-5 (passed-through NVMe). VMs with only virtio disks have no SMART.

- `/etc/smartd.conf`: `DEVICESCAN`, all attributes, short self-test daily 02:00, long test on the 1st at 04:00 (`smart_schedule`), temperature warnings at 45/55 °C.
- smartd.service has `ConditionVirtualization=no`; on VMs the role adds a drop-in that clears it.
- Results go to the journal: `journalctl -u smartd`. Alerts: `prometheus-smartctl-exporter` (port 9633, same drop-in on VMs) → monitoring rules DiskFailing, DiskErrorsGrowing, NvmeMediaErrorsGrowing, NvmeCriticalWarning, on until acked with 👍 (docs/monitoring.md, Servers).
- Manual: `smartctl -a /dev/sdX`, `smartctl -l selftest /dev/sdX`.
