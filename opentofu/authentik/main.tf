terraform {
  required_providers {
    authentik = {
      source  = "goauthentik/authentik"
      version = "~> 2026.11.0"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "~> 5.14"
    }
  }
}

# login: docs/openbao.md
provider "vault" {
  skip_child_token = true
}

ephemeral "vault_kv_secret_v2" "provider" {
  mount = "kv"
  name  = "opentofu/authentik/provider"
}

data "vault_generic_secret" "variables" {
  path = "kv/opentofu/authentik/variables"
}

locals {
  variables = nonsensitive(jsondecode(data.vault_generic_secret.variables.data_json))
}

provider "authentik" {
  url   = ephemeral.vault_kv_secret_v2.provider.data.url
  token = ephemeral.vault_kv_secret_v2.provider.data.token
}
