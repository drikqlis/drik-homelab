# OpenBao

Secrets store for Ansible, OpenTofu and Kubernetes. Inventory group `openbao`: the main node (`openbao_main_node`, bm-1) and a live copy (bm-2, Raft non-voter). Only at home: whoever holds all secrets can reach everything, so no node on a rented server.

- Role `openbao` (tag `openbao`): package, dataset `arch/openbao` (own dataset, so a root rollback never rolls Raft back), config, nightly snapshot, `openbao-takeover`.
- Ports: 8200 API, 8201 between the nodes; opened by `ufw_rules` in group_vars `openbao` (role `ufw`). Clients use `https://bao.drik.it:8200` (DNS: the main node).
- Seal: `static`, key file `/etc/openbao/seal-<id>.key` on the encrypted root. OpenBao opens by itself once the disk is unlocked.
- TLS: own CA, post-quantum (ML-DSA certificates, ML-KEM key exchange only). Clients need `ca.crt` and Go 1.27+ or OpenSSL 3.5+. Browsers have no ML-DSA yet, so the web UI is off.
- Logins, policies and the KV store: `opentofu/openbao`.

## Keep offline (USB or paper)
`seal-<id>.key` (the same on all nodes; without it the data and every snapshot are lost), the recovery key, the restic password + rclone credentials.

## Set up
1. `ansible/roles/openbao/files/bootstrap.sh ~/.config/openbao <host>=<ip>...` on the PC: seal key, CA, node certificates (existing files are kept). The role copies only what a node doesn't have yet.
2. `uv run ansible-playbook configure.yml -i inventory -l openbao -t ufw,openbao,sanoid`
3. On bm-1: `bao operator init -recovery-shares=1 -recovery-threshold=1`. Store the recovery key offline. The copy joins by itself: `bao login`, `bao operator raft list-peers`.
4. On the PC, with the root token (one line at a time, `read` takes the next pasted line as its input):
   ```
   export VAULT_ADDR=https://bao.drik.it:8200 VAULT_CACERT=~/.config/openbao/ca.crt
   IFS= read -rsp 'Root token: ' VAULT_TOKEN && export VAULT_TOKEN
   tofu -chdir=opentofu/openbao apply
   ```
5. On bm-1, passwords (`admin` for people, `iac` for Ansible/OpenTofu runs), also one line at a time:
   ```
   IFS= read -rsp 'New password: ' P && printf %s "$P" | bao write auth/userpass/users/mateusz token_policies=admin password=-
   IFS= read -rsp 'New password: ' P && printf %s "$P" | bao write auth/userpass/users/iac token_policies=iac password=-
   ```
   Test both, then drop the root token:
   ```
   bao login -no-store -method=userpass username=mateusz >/dev/null && echo OK
   bao token revoke -self && rm -f ~/.vault-token
   ```

## Ansible
Values live in `kv/ansible/group_vars/<group>` and `kv/ansible/host_vars/<host>`, one field per variable. Log in once (valid 12 h; the `export` line fits into `~/.bashrc`):
```
export VAULT_ADDR=https://bao.drik.it:8200 VAULT_CACERT=~/.config/openbao/ca.crt
bao login -no-print -method=userpass username=iac
```
Change a value:
```
IFS= read -rsp 'Value: ' V && printf %s "$V" | bao kv patch kv/ansible/group_vars/all restic_password=-
```
A list is easier in an editor: `bao kv get -format=json -field=zfs_devices kv/ansible/host_vars/nas-1`, change it, then `echo '{"zfs_devices": [...]}' | bao kv patch kv/ansible/host_vars/nas-1 -`.

OpenBao down: every run needs the user name and sudo password from it. Put `user_name`, `user_password` and what the role needs (`openbao_client_ips` for the `openbao` group) into a temporary file outside the repo and add `-e @<file>`.

## OpenTofu
`hetzner`, `authentik` and `forgejo` use the same login. `kv/opentofu/<folder>/provider`: API tokens, read while OpenTofu runs, never saved in the state. `kv/opentofu/<folder>/variables`: private values (end up in the state).

## Kubernetes
External Secrets Operator (`apps/external-secrets`) copies values from `kv/k8s/<app>` (named like the folder in `apps/`) into Kubernetes Secrets. `ClusterSecretStore` `openbao` (`apps/external-secrets-store`) holds the address, the CA and the login: the operator's own service account token, accepted by `auth/kubernetes`, read-only and only below `kv/k8s/`.

A Secret with all fields of one path:
```yaml
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata:
  name: <app>-secrets
  namespace: <app>
spec:
  secretStoreRef:
    kind: ClusterSecretStore
    name: openbao
  dataFrom:
    - extract:
        key: k8s/<app>
```
- A changed value reaches the Secret within an hour. Most apps read it only when they start: restart them (`signal-cli` re-reads its `tokens` by itself).
- Check: `kubectl get clustersecretstore,externalsecret -A`.
- Shared values live once under `kv/k8s/shared/`, read by each app's ExternalSecret through `data` entries: `smtp-noreply` (`username`, `password`: the noreply@drik.it mailbox for authentik, vaultwarden, oCIS, dagonite-empire(-dev), Forgejo). A password change there reaches every app within ESO's refresh (1 h default; apps that read mail settings only at start need a restart).
- Every ExternalSecret can read all of `kv/k8s/`, so only cluster admins may create them (`rbac.aggregateTo*` off).
- No validation webhook: a mistake shows up in the ExternalSecret's status, not when it is applied.
- Deleting an ExternalSecret deletes its Secret. The CRDs stay when the Helm release is removed, otherwise every Secret would go with them.
- New OpenBao CA: also in `external-secrets-store-ca.yaml`.

## Renewals
New node certificate: delete `<host>.crt` in the bootstrap dir, rerun `bootstrap.sh`, delete `/etc/openbao/tls.*` on the node, rerun the role.

New seal key:
1. `openssl rand -out ~/.config/openbao/seal-<new>.key 32`, set `openbao_seal_key_id` to the new id.
2. Run the role with `-e openbao_previous_seal_key_id=<old>`, the copy first, then the main node.
3. Wait until the main node is active and logged `upgrading stored keys` (15-20 s; the first attempt fails with "node is not the leader", that is normal).
4. Run the role again without the extra variable. Delete the old key only after a new backup: older snapshots need it.

## Backup
`openbao-backup.timer` (01:45) on bm-1 and bm-2: Raft snapshot from the leader into `/var/lib/openbao-backup/openbao.snap` (login with the node certificate), then sanoid, syncoid to nas-1 and restic like etcd ([backups.md](backups.md)). Snapshots are encrypted; opening one needs `seal.key`.

## Switching nodes
- **Main node dead:** on the copy `sudo openbao-takeover`, then set `openbao_main_node` and point `bao.drik.it` at it. Never let the old main node start OpenBao again as it was (two main nodes): stop it, empty `/var/lib/openbao`, start; it joins as the copy.
- **Planned:** `bao operator raft promote <copy>`, then `bao operator step-down`. Afterwards `openbao_main_node`, DNS, `bao operator raft demote <old main>`.
- While OpenBao is down, Kubernetes keeps the secrets it already has; Ansible and OpenTofu have to wait.

## Recovery
- **Copy lost:** reinstall, run the role; it joins and syncs.
- **Everything lost:** new node with the same seal key, `bao operator init`, then `bao operator raft snapshot restore -force openbao.snap`.
