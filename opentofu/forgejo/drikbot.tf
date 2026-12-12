resource "random_password" "drikbot" {
  length  = 48
  special = false
}

resource "gitea_user" "drikbot" {
  username             = "drikbot"
  login_name           = "drikbot"
  email                = "drikbot@drik.it"
  full_name            = "DrikBot"
  password             = random_password.drikbot.result
  must_change_password = false
  send_notification    = false
  visibility           = "limited"
}

locals {
  bot_teams = {
    lab  = { permission = "write", units = { "repo.code" = "write", "repo.packages" = "write" } }
    apps = { permission = "read", units = { "repo.code" = "read", "repo.packages" = "write" } }
  }
}

resource "gitea_team" "bots" {
  for_each                 = local.bot_teams
  name                     = "bots"
  organisation             = gitea_org.org[each.key].name
  permission               = each.value.permission
  include_all_repositories = true
  units_map                = each.value.units

  lifecycle {
    ignore_changes = [units]
  }
}

resource "gitea_team_membership" "drikbot" {
  for_each = local.bot_teams
  team_id  = gitea_team.bots[each.key].id
  username = gitea_user.drikbot.username
}
