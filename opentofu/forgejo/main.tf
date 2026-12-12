terraform {
  required_providers {
    gitea = {
      source  = "go-gitea/gitea"
      version = "~> 0.8.1"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "~> 5.14"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}

# login: docs/openbao.md; token of the Forgejo admin drikadmin (docs/forgejo.md)
provider "vault" {
  skip_child_token = true
}

ephemeral "vault_kv_secret_v2" "provider" {
  mount = "kv"
  name  = "opentofu/forgejo/provider"
}

provider "gitea" {
  base_url = "https://git.drik.it"
  token    = ephemeral.vault_kv_secret_v2.provider.data.token
}
