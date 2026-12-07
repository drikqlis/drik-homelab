# Ansible and OpenTofu runs: read and write values, no permanent deletes, no settings
path "kv/data/*" {
  capabilities = ["create", "read", "update", "patch"]
}

path "kv/metadata/*" {
  capabilities = ["read", "list"]
}
