data "authentik_flow" "authorization" {
  slug = "default-provider-authorization-implicit-consent"
}

data "authentik_flow" "invalidation" {
  slug = "default-provider-invalidation-flow"
}

data "authentik_certificate_key_pair" "default" {
  name = "authentik Self-signed Certificate"
}

data "authentik_property_mapping_provider_scope" "default" {
  managed_list = [
    "goauthentik.io/providers/oauth2/scope-email",
    "goauthentik.io/providers/oauth2/scope-openid",
    "goauthentik.io/providers/oauth2/scope-profile",
  ]
}

resource "authentik_provider_oauth2" "argocd" {
  name                  = "argocd"
  client_id             = "argocd"
  client_type           = "public"
  authorization_flow    = data.authentik_flow.authorization.id
  invalidation_flow     = data.authentik_flow.invalidation.id
  signing_key           = data.authentik_certificate_key_pair.default.id
  property_mappings     = data.authentik_property_mapping_provider_scope.default.ids
  access_token_validity = "hours=12"
  allowed_redirect_uris = [
    for url in [
      "https://argo.drik.it/auth/callback",
      "https://argo.drik.it/pkce/verify",
      "http://localhost:8085/auth/callback",
    ] : { matching_mode = "strict", redirect_uri_type = "authorization", url = url }
  ]
}

resource "authentik_application" "argocd" {
  name              = "Argo CD"
  slug              = "argocd"
  meta_icon         = "https://raw.githubusercontent.com/cncf/artwork/main/projects/argo/icon/color/argo-icon-color.svg"
  meta_launch_url   = "https://argo.drik.it"
  protocol_provider = authentik_provider_oauth2.argocd.id
}

resource "authentik_policy_binding" "argocd" {
  target = authentik_application.argocd.uuid
  group  = authentik_group.kube_apiserver_admins.id
  order  = 0
}
