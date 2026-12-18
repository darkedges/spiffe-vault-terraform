resource "vault_auth_backend" "approle" {
  type = "approle"
  path = var.approle_mount_path
}

resource "vault_mount" "pki_root" {
  path                      = "pki_root"
  type                      = "pki"
  default_lease_ttl_seconds = 3600 * 24 * 31 * 13     //13 Months
  max_lease_ttl_seconds     = 3600 * 24 * 31 * 12 * 3 //3 Years
}
resource "vault_pki_secret_backend_root_cert" "self-signing-cert" {
  backend              = vault_mount.pki_root.path
  type                 = "internal"
  common_name          = "SelfSigned Root CA for ${var.environment}"
  ttl                  = 3600 * 24 * 31 * 12 * 10 //10 Years
  format               = "pem"
  private_key_format   = "der"
  key_type             = "rsa"
  key_bits             = 2048
  exclude_cn_from_sans = true
  ou                   = "AI Engineering ANZ"
  organization         = "DarkEdges"
}

resource "vault_pki_secret_backend_config_urls" "config_urls" {
  backend                 = vault_mount.pki_root.path
  issuing_certificates    = ["${var.vault_url}/v1/${vault_mount.pki_root.path}/ca"]
  crl_distribution_points = ["${var.vault_url}/v1/${vault_mount.pki_root.path}/crl"]
}

resource "vault_mount" "pki_intermediate" {
  depends_on                = [vault_pki_secret_backend_root_cert.self-signing-cert]
  path                      = "pki_intermediate"
  type                      = "pki"
  default_lease_ttl_seconds = 2678400  //Default expiry of the certificates signed by this CA - 31 days
  max_lease_ttl_seconds     = 24819200 //Max expiry of the certificates signed by this CA - 13 Months
}

resource "vault_pki_secret_backend_key" "private_key" {
  backend  = vault_mount.pki_intermediate.path
  type     = "internal"
  key_name = "private_key"
  key_type = "rsa"
  key_bits = "2048"
}

resource "vault_pki_secret_backend_intermediate_cert_request" "intermediate" {
  depends_on       = [vault_pki_secret_backend_root_cert.self-signing-cert]
  backend          = vault_mount.pki_intermediate.path
  type             = "existing"
  key_ref          = vault_pki_secret_backend_key.private_key.key_id
  managed_key_name = vault_pki_secret_backend_key.private_key.key_name
  common_name      = "Intermediate CA for ${var.environment}"
}
resource "vault_pki_secret_backend_root_sign_intermediate" "intermediate" {
  depends_on           = [vault_pki_secret_backend_root_cert.self-signing-cert, vault_pki_secret_backend_root_cert.self-signing-cert]
  backend              = vault_mount.pki_root.path
  csr                  = vault_pki_secret_backend_intermediate_cert_request.intermediate.csr
  ttl                  = 3600 * 24 * 31 * 12 * 2 //2 Years
  common_name          = "Intermediate CA for ${var.environment}"
  exclude_cn_from_sans = true
  ou                   = "AI Engineering ANZ"
  organization         = "DarkEdges"
}

resource "vault_pki_secret_backend_intermediate_set_signed" "intermediate" {
  depends_on  = [vault_pki_secret_backend_config_urls.config_urls_int]
  backend     = vault_mount.pki_intermediate.path
  certificate = vault_pki_secret_backend_root_sign_intermediate.intermediate.certificate
}

resource "vault_pki_secret_backend_issuer" "default" {
  backend     = vault_pki_secret_backend_intermediate_set_signed.intermediate.backend
  issuer_ref  = vault_pki_secret_backend_intermediate_set_signed.intermediate.imported_issuers[0]
  issuer_name = "default-issuer"
}

resource "vault_pki_secret_backend_intermediate_cert_request" "intermediate-alt" {
  depends_on       = [vault_pki_secret_backend_root_cert.self-signing-cert]
  backend          = vault_mount.pki_intermediate.path
  type             = "existing"
  key_ref          = vault_pki_secret_backend_key.private_key.key_id
  managed_key_name = vault_pki_secret_backend_key.private_key.key_name
  common_name      = "Alt Intermediate CA for ${var.environment}"
}
resource "vault_pki_secret_backend_root_sign_intermediate" "intermediate-alt" {
  depends_on           = [vault_pki_secret_backend_root_cert.self-signing-cert, vault_pki_secret_backend_root_cert.self-signing-cert]
  backend              = vault_mount.pki_root.path
  csr                  = vault_pki_secret_backend_intermediate_cert_request.intermediate-alt.csr
  ttl                  = 3600 * 24 * 31 * 12 * 3 //3 Years
  common_name          = "Alt Intermediate CA for ${var.environment}"
  exclude_cn_from_sans = true
  ou                   = "AI Engineering ANZ"
  organization         = "DarkEdges"
}

resource "vault_pki_secret_backend_intermediate_set_signed" "intermediate-alt" {
  depends_on  = [vault_pki_secret_backend_config_urls.config_urls_int]
  backend     = vault_mount.pki_intermediate.path
  certificate = vault_pki_secret_backend_root_sign_intermediate.intermediate-alt.certificate
}

resource "vault_pki_secret_backend_issuer" "alt-issuer" {
  backend     = vault_pki_secret_backend_intermediate_set_signed.intermediate-alt.backend
  issuer_ref  = vault_pki_secret_backend_intermediate_set_signed.intermediate-alt.imported_issuers[0]
  issuer_name = "alt-issuer"
}


resource "vault_pki_secret_backend_config_urls" "config_urls_int" {
  backend                 = vault_mount.pki_intermediate.path
  issuing_certificates    = ["${var.vault_url}/v1/${vault_mount.pki_intermediate.path}/ca"]
  crl_distribution_points = ["${var.vault_url}/v1/${vault_mount.pki_intermediate.path}/crl"]
}

# resource "vault_github_auth_backend" "darkedges" {
#   organization   = "darkedges"
#   token_ttl      = 3600 * 8      #8 hours
#   token_max_ttl  = 3600 * 24 * 7 #7 days
#   token_policies = [""]
# }
# Both intermediates share one key, so a verifier cannot tell them apart by key. Say which one is the default, so the public
# chain endpoints and the issuing role agree on which CA signs.
resource "vault_pki_secret_backend_config_issuers" "intermediate" {
  backend                       = vault_mount.pki_intermediate.path
  default                       = vault_pki_secret_backend_issuer.default.issuer_id
  default_follows_latest_issuer = false
}
