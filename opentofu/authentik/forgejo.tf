# Forgejo at git.drik.it (kubernetes/apps/forgejo, docs/forgejo.md); secret forgejo_client_secret, also in kv/k8s/forgejo
resource "authentik_provider_oauth2" "forgejo" {
  name                  = "forgejo"
  client_id             = "forgejo"
  client_type           = "confidential"
  client_secret         = sensitive(local.variables.forgejo_client_secret)
  authorization_flow    = data.authentik_flow.authorization.id
  invalidation_flow     = data.authentik_flow.invalidation.id
  signing_key           = data.authentik_certificate_key_pair.default.id
  property_mappings     = data.authentik_property_mapping_provider_scope.default.ids
  access_token_validity = "hours=12"
  grant_types           = ["authorization_code", "refresh_token"]
  allowed_redirect_uris = [
    { matching_mode = "strict", redirect_uri_type = "authorization", url = "https://git.drik.it/user/oauth2/authentik/callback" },
  ]
}

resource "authentik_application" "forgejo" {
  name              = "Forgejo"
  slug              = "forgejo"
  meta_icon         = "https://codeberg.org/forgejo/forgejo/raw/branch/forgejo/assets/logo.svg"
  meta_launch_url   = "https://git.drik.it"
  protocol_provider = authentik_provider_oauth2.forgejo.id
}

resource "authentik_group" "forgejo_admins" {
  name  = "forgejo-admins"
  users = [authentik_user.user["user1"].id]
}

resource "authentik_policy_binding" "forgejo" {
  target = authentik_application.forgejo.uuid
  group  = authentik_group.forgejo_admins.id
  order  = 0
}
