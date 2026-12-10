# VictoriaLogs' web UI behind Envoy Gateway's OIDC (kubernetes/apps/monitoring/logs.yaml); the client secret is
# in kv/opentofu/authentik/variables (logs_client_secret) and kv/k8s/monitoring (logs-oidc-client-secret)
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
