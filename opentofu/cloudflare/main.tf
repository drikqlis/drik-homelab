terraform {
  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.30"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "~> 5.14"
    }
  }
}

provider "vault" {
  skip_child_token = true
}

ephemeral "vault_kv_secret_v2" "provider" {
  mount = "kv"
  name  = "opentofu/cloudflare/provider"
}

data "vault_generic_secret" "variables" {
  path = "kv/opentofu/cloudflare/variables"
}

locals {
  variables = nonsensitive(jsondecode(data.vault_generic_secret.variables.data_json))
}

provider "cloudflare" {
  api_token = ephemeral.vault_kv_secret_v2.provider.data.cloudflare_token
}

data "cloudflare_zone" "drik_it" {
  filter = {
    name = "drik.it"
  }
}

locals {
  zone_id = data.cloudflare_zone.drik_it.zone_id

  mail_srv = {
    "_imaps._tcp"        = 993
    "_submissions._tcp"  = 465
    "_autodiscover._tcp" = 443
    "_caldavs._tcp"      = 443
    "_carddavs._tcp"     = 443
  }
}

resource "cloudflare_dns_record" "home" {
  zone_id = local.zone_id
  name    = "drik.it"
  type    = "A"
  content = local.variables.home_ip
  ttl     = 1
  proxied = false
}

resource "cloudflare_dns_record" "home_names" {
  for_each = toset(local.variables.home_names)
  zone_id  = local.zone_id
  name     = "${each.key}.drik.it"
  type     = "CNAME"
  content  = "drik.it"
  ttl      = 1
  proxied  = false
}

resource "cloudflare_dns_record" "mail" {
  zone_id = local.zone_id
  name    = "mail.drik.it"
  type    = "A"
  content = local.variables.mail_ip
  ttl     = 1
  proxied = false
}

resource "cloudflare_dns_record" "mail_1" {
  zone_id = local.zone_id
  name    = "mail-1.drik.it"
  type    = "CNAME"
  content = "mail.drik.it"
  ttl     = 1
  proxied = false
}

resource "cloudflare_dns_record" "mta_sts" {
  zone_id = local.zone_id
  name    = "mta-sts.drik.it"
  type    = "CNAME"
  content = "mail.drik.it"
  ttl     = 1
  proxied = false
}

resource "cloudflare_dns_record" "mta_sts_id" {
  zone_id = local.zone_id
  name    = "_mta-sts.drik.it"
  type    = "TXT"
  content = "\"v=STSv1; id=20261211\""
  ttl     = 1
}

resource "cloudflare_dns_record" "vps_1" {
  zone_id = local.zone_id
  name    = "vps-1.drik.it"
  type    = "A"
  content = local.variables.mail_ip
  ttl     = 1
  proxied = false
}

resource "cloudflare_dns_record" "mail_names" {
  for_each = toset(["autoconfig", "autodiscover"])
  zone_id  = local.zone_id
  name     = "${each.key}.drik.it"
  type     = "CNAME"
  content  = "mail.drik.it"
  ttl      = 1
  proxied  = false
}

resource "cloudflare_dns_record" "mx" {
  zone_id  = local.zone_id
  name     = "drik.it"
  type     = "MX"
  content  = "mail.drik.it"
  priority = 10
  ttl      = 1
}

resource "cloudflare_dns_record" "spf" {
  zone_id = local.zone_id
  name    = "drik.it"
  type    = "TXT"
  content = "\"v=spf1 mx -all\""
  ttl     = 1
}

resource "cloudflare_dns_record" "dmarc" {
  zone_id = local.zone_id
  name    = "_dmarc.drik.it"
  type    = "TXT"
  content = "\"v=DMARC1; p=reject; rua=mailto:dmarc@drik.it\""
  ttl     = 1
}

resource "cloudflare_dns_record" "tls_rpt" {
  zone_id = local.zone_id
  name    = "_smtp._tls.drik.it"
  type    = "TXT"
  content = "\"v=TLSRPTv1; rua=mailto:tlsrpt@drik.it\""
  ttl     = 1
}


resource "cloudflare_dns_record" "dkim" {
  zone_id = local.zone_id
  name    = "dkim._domainkey.drik.it"
  type    = "TXT"
  content = "\"v=DKIM1;k=rsa;t=s;s=email;p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEArH/vm6XcG1UjQXG3Z6KSUVCOD57/eLLTIXFwaJWVuDH384FLARmvS80tyeb5XUCC3X1fAxSQKkTYQ8zc878DaxoDckO6TRIJ40+s40oCwfrmlNK+afmhQhRtY+ioGkENzVHDotFPRVxUCY0NbISWjtX/dpUj0n6f/mguudFJmuIybpZD0kxFeuo\" \"zb6EC2UFpsEv2/TX2lT3g0jkKFKSO2Ti/0i9Sb9cKDIEJDTAB5Y8PqByWU6IV0aZnr6l+oLjhV3et6UEk1yp3dI7hin35t6l8NOiuyObghUlEljA9neGmERUzrM9hAyxiO027p7UHqsLYBr4XMwBX5uejSpBlIwIDAQAB\""
  ttl     = 1
}

resource "cloudflare_dns_record" "caa" {
  zone_id = local.zone_id
  name    = "drik.it"
  type    = "CAA"
  ttl     = 1
  data = {
    flags = 128
    tag   = "issue"
    value = "letsencrypt.org"
  }
}

resource "cloudflare_dns_record" "mail_srv" {
  for_each = local.mail_srv
  zone_id  = local.zone_id
  name     = "${each.key}.drik.it"
  type     = "SRV"
  ttl      = 1
  priority = 0
  data = {
    priority = 0
    weight   = 1
    port     = each.value
    target   = "mail.drik.it"
  }
}

resource "cloudflare_dns_record" "dav_path" {
  for_each = toset(["_caldavs._tcp", "_carddavs._tcp"])
  zone_id  = local.zone_id
  name     = "${each.key}.drik.it"
  type     = "TXT"
  content  = "\"path=/SOGo/dav/\""
  ttl      = 1
}
