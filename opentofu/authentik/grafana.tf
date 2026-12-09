resource "authentik_provider_oauth2" "grafana" {
  name                  = "grafana"
  client_id             = "grafana"
  client_type           = "public"
  authorization_flow    = data.authentik_flow.authorization.id
  invalidation_flow     = data.authentik_flow.invalidation.id
  signing_key           = data.authentik_certificate_key_pair.default.id
  property_mappings     = data.authentik_property_mapping_provider_scope.default.ids
  access_token_validity = "hours=12"
  grant_types           = ["authorization_code", "refresh_token"]
  allowed_redirect_uris = [
    { matching_mode = "strict", redirect_uri_type = "authorization", url = "https://grafana.drik.it/login/generic_oauth" },
  ]
}

resource "authentik_application" "grafana" {
  name              = "Grafana"
  slug              = "grafana"
  meta_icon         = "https://raw.githubusercontent.com/grafana/grafana/main/public/img/grafana_icon.svg"
  meta_launch_url   = "https://grafana.drik.it"
  protocol_provider = authentik_provider_oauth2.grafana.id
}

resource "authentik_policy_binding" "grafana" {
  target = authentik_application.grafana.uuid
  group  = authentik_group.kube_apiserver_admins.id
  order  = 0
}
