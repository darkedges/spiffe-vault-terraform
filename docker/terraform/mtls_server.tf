# The server side of the mTLS test: its certificate is an X.509-SVID with a DNS name (so clients such as curl can check the host
# name) and one URI SAN, its SPIFFE ID. The caller identity roles (spiffe-svid) have no DNS names on purpose, so this is a role of its own,
# fixed to this one server, not the entity-templated one.

locals {
  # Kubernetes workloads use the form spiffe://<trust domain>/ns/<namespace>/sa/<service account>.
  mtls_server_spiffe_id = "spiffe://${var.trust_domain}/ns/${var.mtls_server_namespace}/sa/${var.mtls_server_service_account}"

  mtls_server_dns_names = [
    var.mtls_server_service,
    "${var.mtls_server_service}.${var.mtls_server_namespace}",
    "${var.mtls_server_service}.${var.mtls_server_namespace}.svc",
    "${var.mtls_server_service}.${var.mtls_server_namespace}.svc.cluster.local",
  ]
}

resource "vault_pki_secret_backend_role" "spiffe_server" {
  backend    = vault_mount.pki_intermediate.path
  name       = "spiffe-server"
  issuer_ref = vault_pki_secret_backend_issuer.default.issuer_ref

  ttl     = var.mtls_server_ttl
  max_ttl = var.svid_max_ttl

  key_type = "ec"
  key_bits = 256

  # Only this service's names, exactly: no wildcards, no sub-domains, no IP addresses, no other URI.
  allow_any_name            = false
  allow_bare_domains        = true
  allow_subdomains          = false
  allow_localhost           = false
  allow_ip_sans             = false
  enforce_hostnames         = true
  require_cn                = false
  allowed_domains           = local.mtls_server_dns_names
  allowed_uri_sans          = [local.mtls_server_spiffe_id]
  allowed_uri_sans_template = false

  key_usage     = ["DigitalSignature"]
  ext_key_usage = ["ServerAuth", "ClientAuth"]
  no_store      = true
}

resource "vault_policy" "mtls_server_issue" {
  name   = "mtls-server-issue"
  policy = <<EOF2
# The server may ask for its own certificate and nothing else.
path "pki_intermediate/issue/spiffe-server" {
  capabilities = ["update"]
}
EOF2
}

# The service account signs in to Vault with its Kubernetes token (Vault Secrets Operator does this for the server).
resource "vault_kubernetes_auth_backend_role" "mtls_server" {
  count = var.create_mtls_server_kubernetes_role ? 1 : 0

  backend                          = var.kubernetes_auth_path
  role_name                        = "mtls-server"
  bound_service_account_names      = [var.mtls_server_service_account]
  bound_service_account_namespaces = [var.mtls_server_namespace]
  token_policies                   = [vault_policy.mtls_server_issue.name]
  token_ttl                        = 3600
  token_max_ttl                    = 3600
}

output "mtls_server_spiffe_id" {
  description = "The SPIFFE ID in the mTLS test server's certificate."
  value       = local.mtls_server_spiffe_id
}
