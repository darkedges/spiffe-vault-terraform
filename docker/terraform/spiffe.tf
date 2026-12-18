# SPIFFE alignment: IDs, X.509-SVIDs and the check that keeps both valid.
#
# Spec references: SPIFFE-ID (trust domain and path rules) and X509-SVID (one URI SAN, digitalSignature, not a CA).

locals {
  # SPIFFE-ID: a path segment is letters, digits, '.', '-', '_'; never empty, never '.' or '..'.
  spiffe_segment = "^[A-Za-z0-9._-]+$"

  human_spiffe_name = {
    for k, v in local.human_identities_map :
    k => try(v.identity.spiffe_name, lower(replace(v.identity.name, "/[^A-Za-z0-9._-]+/", "-")))
  }

  human_spiffe_ids = {
    for k, v in local.human_identities_map :
    k => "spiffe://${var.trust_domain}/human/${v.identity.role}/${v.identity.team}/${local.human_spiffe_name[k]}"
  }

  application_spiffe_ids = {
    for k, v in local.application_identities_map :
    k => "spiffe://${var.trust_domain}/application/${v.identity.environment}/${v.identity.business_unit}/${v.identity.name}"
  }

  # A GitHub workload: spiffe://<trust domain>/github/<owner>/<repository>
  github_spiffe_ids = {
    for k, v in local.github_identities_map :
    k => "spiffe://${var.trust_domain}/github/${v.identity.owner}/${v.identity.repo}"
  }

  # The audience of the application identity token: the service that consumes it, as a SPIFFE ID of its own.
  gateway_audience = "spiffe://${var.trust_domain}/gateway"
  human_audience   = "spiffe://${var.trust_domain}/gateway"
}

# An X.509-SVID is a leaf certificate with exactly one URI SAN, the caller's SPIFFE ID.
# The role lets an entity ask only for the ID stored in its own metadata (identity templating), so an AppRole, a certificate
# or a GitHub workflow can never get an SVID for somebody else.
resource "vault_pki_secret_backend_role" "spiffe_svid" {
  backend = vault_mount.pki_intermediate.path
  name    = "spiffe-svid"

  issuer_ref = vault_pki_secret_backend_issuer.default.issuer_ref

  ttl     = var.svid_ttl
  max_ttl = var.svid_max_ttl

  # EC P-256 keys, the SPIFFE recommendation for SVIDs.
  key_type = "ec"
  key_bits = 256

  # No DNS or IP names: the URI SAN is the identity. No CN needed (a SPIFFE verifier ignores it).
  allow_any_name            = false
  allow_bare_domains        = false
  allow_subdomains          = false
  allow_localhost           = false
  allow_ip_sans             = false
  enforce_hostnames         = false
  require_cn                = false
  allowed_uri_sans          = ["{{identity.entity.metadata.spiffe_id}}"]
  allowed_uri_sans_template = true

  # digitalSignature only (never keyCertSign or cRLSign), usable as client and server.
  key_usage     = ["DigitalSignature"]
  ext_key_usage = ["ServerAuth", "ClientAuth"]

  # An SVID is short-lived and never revoked, so keep nothing.
  no_store = true

  depends_on = [vault_mount.pki_intermediate]
}

resource "vault_policy" "spiffe_svid_issue" {
  name   = "spiffe-svid-issue"
  policy = <<EOF2
# issue: Vault makes the key. sign: the workload keeps its own key and sends a CSR (the SPIFFE norm).
path "pki_intermediate/issue/spiffe-svid" {
  capabilities = ["update"]
}

path "pki_intermediate/sign/spiffe-svid" {
  capabilities = ["update"]
}
EOF2
}
