path "kv/data/k8s/*" {
  capabilities = ["read"]
}

path "kv/metadata/k8s/*" {
  capabilities = ["read", "list"]
}
