# VictoriaLogs at logs.drik.it (kubernetes/apps/monitoring/logs.yaml): the web UI behind Envoy Gateway's OIDC (client
# secret logs_client_secret, also in kv/k8s/monitoring) and one upload login per server
resource "authentik_provider_oauth2" "logs" {
  name                  = "logs"
  client_id             = "logs"
  client_type           = "confidential"
  client_secret         = sensitive(local.variables.logs_client_secret)
  authorization_flow    = data.authentik_flow.authorization.id
  invalidation_flow     = data.authentik_flow.invalidation.id
  signing_key           = data.authentik_certificate_key_pair.default.id
  property_mappings     = data.authentik_property_mapping_provider_scope.default.ids
  access_token_validity = "hours=12"
  grant_types           = ["authorization_code", "refresh_token"]
  allowed_redirect_uris = [
    { matching_mode = "strict", redirect_uri_type = "authorization", url = "https://logs.drik.it/oauth2/callback" },
  ]
}

resource "authentik_application" "logs" {
  name              = "VictoriaLogs"
  slug              = "logs"
  meta_icon         = "https://raw.githubusercontent.com/VictoriaMetrics/VictoriaLogs/master/app/vmui/packages/vmui/assets/favicon.svg"
  meta_launch_url   = "https://logs.drik.it"
  protocol_provider = authentik_provider_oauth2.logs.id
}

resource "authentik_policy_binding" "logs" {
  target = authentik_application.logs.uuid
  group  = authentik_group.kube_apiserver_admins.id
  order  = 0
}

locals {
  # servers whose Fluent Bit sends their journal (Ansible fluent_bit_enabled: groups baremetal, vm); the Envoy check
  # in kubernetes/apps/monitoring/logs.yaml lists the same client IDs. Secrets: logs_upload_secrets (host -> secret)
  log_hosts = toset(["bm-1", "bm-2", "nas-1", "kube-1", "kube-2", "kube-3", "kube-4", "kube-5"])
}

# client credentials only; global issuer (https://auth.drik.it/), so Envoy checks one issuer for all of them
resource "authentik_provider_oauth2" "logs_upload" {
  for_each              = local.log_hosts
  name                  = "logs-upload-${each.key}"
  client_id             = "logs-upload-${each.key}"
  client_type           = "confidential"
  client_secret         = sensitive(local.variables.logs_upload_secrets[each.key])
  authorization_flow    = data.authentik_flow.authorization.id
  invalidation_flow     = data.authentik_flow.invalidation.id
  signing_key           = data.authentik_certificate_key_pair.default.id
  property_mappings     = data.authentik_property_mapping_provider_scope.default.ids
  issuer_mode           = "global"
  access_token_validity = "hours=12"
  grant_types           = ["client_credentials"]
}

resource "authentik_application" "logs_upload" {
  for_each          = local.log_hosts
  name              = "Logs upload ${each.key}"
  slug              = "logs-upload-${each.key}"
  meta_launch_url   = "blank://blank"
  protocol_provider = authentik_provider_oauth2.logs_upload[each.key].id
}
