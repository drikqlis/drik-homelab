terraform {
  required_providers {
    hcloud = {
      source  = "hetznercloud/hcloud"
      version = "~> 1.71"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "~> 5.14"
    }
  }
}

# login: docs/openbao.md
provider "vault" {
  skip_child_token = true
}

ephemeral "vault_kv_secret_v2" "provider" {
  mount = "kv"
  name  = "opentofu/hetzner/provider"
}

data "vault_generic_secret" "variables" {
  path = "kv/opentofu/hetzner/variables"
}

locals {
  variables = nonsensitive(jsondecode(data.vault_generic_secret.variables.data_json))
}

provider "hcloud" {
  token = ephemeral.vault_kv_secret_v2.provider.data.hcloud_token
}

resource "hcloud_ssh_key" "mk_ssh_key" {
  name       = "mk_ssh_key"
  public_key = local.variables.mk_ssh_key
}

resource "hcloud_firewall" "vps_1_firewall" {
  name = "vps_1_firewall"
  rule {
    direction   = "in"
    protocol    = "icmp"
    description = "ping"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }
  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = local.variables.ssh_port
    source_ips  = local.variables.ssh_source_ips
    description = "ssh"
  }
  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "80"
    description = "http"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }
  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "443"
    description = "https"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }
  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "25"
    description = "smtp"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }
  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "465"
    description = "smtps"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }
  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "587"
    description = "submission"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }
  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "143"
    description = "imap"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }
  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "993"
    description = "imaps"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }
  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "110"
    description = "pop3"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }
  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "995"
    description = "pop3s"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }
  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "4190"
    description = "managesieve"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }
}

resource "hcloud_primary_ip" "vps_1_primary_ip" {
  name        = "vps-1-primary-ip"
  location    = "hel1"
  type        = "ipv4"
  auto_delete = false
}

resource "hcloud_server" "vps_1" {
  name         = "vps-1"
  image        = "rocky-9"
  iso          = "111971"
  server_type  = "cx32"
  firewall_ids = [hcloud_firewall.vps_1_firewall.id]
  location     = "hel1"
  backups      = true
  ssh_keys     = [hcloud_ssh_key.mk_ssh_key.id]
  public_net {
    ipv4_enabled = true
    ipv4         = hcloud_primary_ip.vps_1_primary_ip.id
    ipv6_enabled = false
  }
}

resource "hcloud_rdns" "vps_1_ptr" {
  server_id  = hcloud_server.vps_1.id
  ip_address = hcloud_server.vps_1.ipv4_address
  dns_ptr    = local.variables.vps_1_ptr_record
}

locals {
  mail_ports = {
    "80"  = "http", "443" = "https", "25" = "smtp", "465" = "smtps", "587" = "submission",
    "143" = "imap", "993" = "imaps", "110" = "pop3", "995" = "pop3s", "4190" = "managesieve"
  }
}

resource "hcloud_firewall" "unlock_firewall" {
  name = "unlock_firewall"
  rule {
    direction   = "in"
    protocol    = "icmp"
    description = "ping"
    source_ips  = local.variables.ssh_source_ips
  }
  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "22"
    source_ips  = local.variables.ssh_source_ips
    description = "initramfs ssh unlock, install ISO"
  }
}

resource "hcloud_firewall" "mail_firewall" {
  name = "mail_firewall"
  dynamic "rule" {
    for_each = local.mail_ports
    content {
      direction   = "in"
      protocol    = "tcp"
      port        = rule.key
      description = rule.value
      source_ips  = ["0.0.0.0/0", "::/0"]
    }
  }
}

import {
  to = hcloud_server.bao_1
  id = "179298736"
}

resource "hcloud_server" "bao_1" {
  name         = "bao-1"
  image        = "debian-13"
  server_type  = "cx23"
  location     = "hel1"
  firewall_ids = [hcloud_firewall.unlock_firewall.id]
  backups      = false
  ssh_keys     = [hcloud_ssh_key.mk_ssh_key.id]
  public_net {
    ipv4_enabled = true
    ipv6_enabled = false
  }
  lifecycle {
    ignore_changes = [image, ssh_keys]
  }
}

import {
  to = hcloud_server.mail_1
  id = "179298651"
}

resource "hcloud_server" "mail_1" {
  name         = "mail-1"
  image        = "debian-13"
  server_type  = "cx33"
  location     = "hel1"
  firewall_ids = [hcloud_firewall.unlock_firewall.id, hcloud_firewall.mail_firewall.id]
  backups      = false
  ssh_keys     = [hcloud_ssh_key.mk_ssh_key.id]
  public_net {
    ipv4_enabled = true
    ipv6_enabled = false
  }
  lifecycle {
    ignore_changes = [image, ssh_keys]
  }
}
