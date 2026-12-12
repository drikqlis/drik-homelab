locals {
  orgs = {
    lab   = { id = 2, owners_team = 1 }
    apps  = { id = 3, owners_team = 2 }
    mods  = { id = 4, owners_team = 3 }
    ai    = { id = 5, owners_team = 4 }
    forks = { id = 6, owners_team = 5 }
  }
}

# public so packages are pullable without login; repos stay private (docs/forgejo.md)
resource "gitea_org" "org" {
  for_each                      = local.orgs
  name                          = each.key
  visibility                    = "public"
  repo_admin_change_team_access = true
}

resource "gitea_team_membership" "owner" {
  for_each = local.orgs
  team_id  = each.value.owners_team
  username = "mateusz"
}

import {
  for_each = local.orgs
  to       = gitea_org.org[each.key]
  id       = each.value.id
}

import {
  for_each = local.orgs
  to       = gitea_team_membership.owner[each.key]
  id       = "${each.value.owners_team}/mateusz"
}
