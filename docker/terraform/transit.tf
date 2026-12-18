# What the AI Gateway's credential broker needs from Vault (aigateway issue 65): sign with keys that never leave Vault,
# and read the secrets it is pointed at. Nothing else.

resource "vault_mount" "transit" {
  path        = "transit"
  type        = "transit"
  description = "Signing keys that never leave Vault"
}

resource "vault_policy" "aigateway_broker" {
  name   = "aigateway-broker"
  policy = <<EOF2
# The gateway creates and rotates its own keys, named aigw-<environment>-<gateway>-credential. It cannot export them:
# the gateway makes them with exportable=false and Vault refuses to change that afterwards.
path "transit/keys/aigw-*" {
  capabilities = ["create", "read", "update"]
}

path "transit/sign/aigw-*" {
  capabilities = ["update"]
}

# Secrets the broker is pointed at (KV v2).
path "secret/data/aigw/*" {
  capabilities = ["read"]
}

# Its own SPIFFE tokens.
path "identity/oidc/token/application_identity" {
  capabilities = ["read"]
}
EOF2
}
