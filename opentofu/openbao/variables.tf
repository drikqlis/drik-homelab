variable "ca_cert_file" {
  type    = string
  default = "~/.config/openbao/ca.crt"
}

variable "kubernetes_issuer" {
  type = string
}

variable "kubernetes_sa_public_key" {
  type = string
}
