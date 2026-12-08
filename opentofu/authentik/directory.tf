resource "authentik_user" "user" {
  for_each = local.variables.users

  username = each.value.username
  email = each.value.email
  name = each.value.name
}

import {
  to = authentik_user.user["user15"]
  id = "22"
}

resource "authentik_group" "authentik_admins" {
  name = "authentik-admins"
  is_superuser = true
  users = [authentik_user.user["user1"].id,
          authentik_user.user["user2"].id]
}

resource "authentik_group" "jellyfin_admins" {
  name = "jellyfin-admins"
  users = [authentik_user.user["user1"].id,
          authentik_user.user["user2"].id]
}

resource "authentik_group" "jellyfin_users" {
  name = "jellyfin-users"
  users = [for user in authentik_user.user : user.id]
}

resource "authentik_group" "immich_users" {
  name = "immich-users"
  users = [authentik_user.user["user1"].id,
          authentik_user.user["user2"].id,
          authentik_user.user["user3"].id,
          authentik_user.user["user5"].id,
          authentik_user.user["user7"].id,
          authentik_user.user["user8"].id,
          authentik_user.user["user9"].id,
          authentik_user.user["user14"].id]
}

resource "authentik_group" "kube_apiserver_admins" {
  name = "kube-apiserver-admins"
  users = [authentik_user.user["user1"].id,
          authentik_user.user["user2"].id]
}

resource "authentik_group" "dagonite_empire_kube_admins" {
  name = "dagonite-empire-kube-admins"
  users = [authentik_user.user["user5"].id]
}
