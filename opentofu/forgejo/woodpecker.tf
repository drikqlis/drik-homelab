resource "gitea_oauth2_app" "woodpecker" {
  name                = "woodpecker"
  redirect_uris       = ["https://ci.drik.it/authorize"]
  confidential_client = true
}

resource "random_password" "woodpecker_agent" {
  length  = 64
  special = false
}

resource "random_password" "woodpecker_grpc" {
  length  = 64
  special = false
}

resource "vault_kv_secret_v2" "woodpecker" {
  mount = "kv"
  name  = "k8s/woodpecker"
  data_json = jsonencode({
    agent_secret          = random_password.woodpecker_agent.result
    grpc_secret           = random_password.woodpecker_grpc.result
    forgejo_client_id     = gitea_oauth2_app.woodpecker.client_id
    forgejo_client_secret = gitea_oauth2_app.woodpecker.client_secret
  })
}
