# OpenBao

Secrets store for Ansible, OpenTofu and Kubernetes. Three Raft nodes (inventory group `openbao`): bm-1, bm-2, bao-1 (off-site, over WireGuard). Two of three must be up.

- Role `openbao` (tag `openbao`): package, dataset `arch/openbao` (own dataset, so a root rollback never rolls Raft back), config, nightly snapshot on bm-1/bm-2.
- Ports: 8200 API, 8201 between the nodes; opened by `ufw_rules` in group_vars `openbao` (role `ufw`). Clients use `https://bao.drik.it:8200` (bm-1 + bm-2); standbys forward to the leader.
- Seal: `static`, key file `/etc/openbao/seal.key` on the encrypted root. OpenBao opens by itself once the disk is unlocked.
- TLS: own CA, post-quantum (ML-DSA certificates, ML-KEM key exchange only). Clients need `ca.crt` and Go 1.27+ or OpenSSL 3.5+. Browsers have no ML-DSA yet, so the web UI is off.
- Logins, policies and the KV store: `opentofu/openbao`.

## Keep offline (USB or paper)
`seal.key` (the same on all nodes; without it the data and every snapshot are lost), the recovery key, the restic password + rclone credentials.

## Set up
1. `ansible/roles/openbao/files/bootstrap.sh ~/.config/openbao <host>=<ip>...` on the PC: seal key, CA, node certificates (existing files are kept). The role copies them only to a node without `/etc/openbao/tls.crt`.
2. `uv run ansible-playbook configure.yml -i inventory -l openbao -t wireguard,ufw,openbao,sanoid`
3. On bm-1: `bao operator init -recovery-shares=1 -recovery-threshold=1`. Store the recovery key offline. The other nodes join by themselves: `bao login`, `bao operator raft list-peers`.
4. On the PC, with the root token:
   ```
   export VAULT_ADDR=https://bao.drik.it:8200 VAULT_CACERT=~/.config/openbao/ca.crt
   read -rs VAULT_TOKEN && export VAULT_TOKEN
   tofu -chdir=opentofu/openbao apply
   ```
5. On bm-1, passwords (`admin` for people, `iac` for Ansible/OpenTofu runs), then drop the root token:
   ```
   read -rs P && printf %s "$P" | bao write auth/userpass/users/mateusz token_policies=admin password=-
   read -rs P && printf %s "$P" | bao write auth/userpass/users/iac token_policies=iac password=-
   bao token revoke -self; rm -f ~/.vault-token; unset P
   ```

New node certificate: delete `<host>.crt` in the bootstrap dir, rerun `bootstrap.sh`, delete `/etc/openbao/tls.crt` on the node, rerun the role.

## Backup
`openbao-backup.timer` (01:45) on bm-1 and bm-2: Raft snapshot from the leader into `/var/lib/openbao-backup/openbao.snap` (login with the node certificate), then sanoid, syncoid to nas-1 and restic like etcd ([backups.md](backups.md)). Snapshots are encrypted; opening one needs `seal.key`.

## Recovery
- **One node lost:** reinstall, run the role; it joins and syncs. Old entry: `bao operator raft remove-peer <host>`.
- **Two nodes lost for good:** on the remaining node stop `openbao`, write `/var/lib/openbao/raft/peers.json` with only itself (owner `openbao`), start:
  ```
  [{"id": "<host>", "address": "<ip>:8201", "non_voter": false}]
  ```
  Nodes added back later must start with an empty `/var/lib/openbao`.
- **bao-1 with the house down:** sshd listens only on the tunnel, so log in on the Hetzner console; then as above.
- **Everything lost:** new node with the same `seal.key`, `bao operator init`, then `bao operator raft snapshot restore -force openbao.snap`.
