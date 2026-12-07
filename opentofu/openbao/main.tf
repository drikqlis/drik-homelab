# VAULT_ADDR, VAULT_CACERT and VAULT_TOKEN come from the environment
terraform {
  required_providers {
    vault = {
      source  = "hashicorp/vault"
      version = "~> 5.14"
    }
  }
}

provider "vault" {
  skip_child_token = true
}

resource "vault_mount" "kv" {
  path    = "kv"
  type    = "kv"
  options = { version = "2" }
}

resource "vault_policy" "this" {
  for_each = fileset("${path.module}/policies", "*.hcl")
  name     = trimsuffix(each.value, ".hcl")
  policy   = file("${path.module}/policies/${each.value}")
}

resource "vault_auth_backend" "userpass" {
  type = "userpass"
  tune {
    default_lease_ttl = "12h"
    max_lease_ttl     = "12h"
  }
}

# openbao-backup on bm-1/bm-2, with the node certificate
resource "vault_auth_backend" "cert" {
  type = "cert"
}

resource "vault_cert_auth_backend_role" "snapshot" {
  backend              = vault_auth_backend.cert.path
  name                 = "snapshot"
  certificate          = file(pathexpand(var.ca_cert_file))
  allowed_common_names = ["bm-1", "bm-2"]
  token_policies       = ["snapshot"]
  token_ttl            = 600
  token_max_ttl        = 600
}

# External Secrets Operator. Static key: OpenBao never has to reach the Kubernetes API.
resource "vault_jwt_auth_backend" "kubernetes" {
  path                   = "kubernetes"
  type                   = "jwt"
  bound_issuer           = var.kubernetes_issuer
  jwt_validation_pubkeys = [var.kubernetes_sa_public_key]
}

resource "vault_jwt_auth_backend_role" "external_secrets" {
  backend         = vault_jwt_auth_backend.kubernetes.path
  role_name       = "external-secrets"
  role_type       = "jwt"
  user_claim      = "sub"
  bound_audiences = ["openbao"]
  bound_subject   = "system:serviceaccount:external-secrets:external-secrets"
  token_policies  = ["external-secrets"]
  token_ttl       = 3600
  token_max_ttl   = 3600
}
