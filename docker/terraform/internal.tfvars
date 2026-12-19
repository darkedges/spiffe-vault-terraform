# For https://vault.internal.darkedges.com, a Vault that other projects share.
#   terraform plan -var-file=internal.tfvars -out=spiffe.plan
# The address and token come from VAULT_ADDR and VAULT_TOKEN, never from a file.

vault_url               = "https://vault.internal.darkedges.com"
github_actions_audience = "https://vault.internal.darkedges.com"

# approle/ already exists and is used by others: take a mount of our own.
approle_mount_path = "spiffe-approle"
cert_mount_path    = "spiffe-cert"

# The demo identities of the dev container are not wanted here.
skip_config_files = [
  "identities/application_chatbot.yaml",
  "identities/human_nirving.yaml",
  "identity_groups/identity_group_chatbot.yaml",
  "pki-auth-roles/chatbot.yaml",
  "applications/app-chatbot.yaml",
]

# The Kubernetes auth role the mTLS test server's operator signs in with. It exists on this Vault, so a plan without this line would
# delete it and the server could not renew its certificate.
create_mtls_server_kubernetes_role = true

# JFrog Cloud cannot reach vault.internal.*, and it fetches the signing keys from the issuer named in the token. vault-oidc.darkedges.com serves
# only the discovery document and keys (cloudflare-ssl, vault_public.tf). Verifiers must expect this issuer: the mTLS test server's JWT_ISSUER.
# It was vault.darkedges.com; JFrog Cloud never fetched from that name after one early look at the old internal issuer, so a fresh URL is used.
oidc_issuer_url = "https://vault-oidc.darkedges.com"
