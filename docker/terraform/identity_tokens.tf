resource "vault_identity_oidc" "default" {
  # The iss of every token and the issuer in the discovery document. Services that cannot reach Vault's internal name (JFrog Cloud) fetch
  # the keys from this host, so it must be one they can reach: see oidc_issuer_url.
  issuer = coalesce(var.oidc_issuer_url, var.vault_url)
}

resource "vault_identity_oidc_key" "application_identity" {
  name             = "application_identity"
  algorithm        = "RS256"
  rotation_period  = 86400
  verification_ttl = 86400
}

resource "vault_identity_oidc_role" "application_identity" {
  name      = "application_identity"
  key       = vault_identity_oidc_key.application_identity.name
  client_id = local.gateway_audience
  ttl       = 86400

  template = <<EOT
{
  "azp": {{identity.entity.metadata.spiffe_id}},
  "nbf": {{time.now}},
  "groups": {{identity.entity.groups.names}},
  "appinfo": {
    "business_unit": {{identity.entity.metadata.business_unit}},
    "environment": {{identity.entity.metadata.environment}}
  }
}
EOT
}

resource "vault_identity_oidc_key_allowed_client_id" "application_identity" {
  key_name          = vault_identity_oidc_key.application_identity.name
  allowed_client_id = vault_identity_oidc_role.application_identity.client_id
}

resource "vault_policy" "application-identity-token-policies" {
  name   = "application-identity-token-policies"
  policy = <<EOF
 path "identity/oidc/token/application_identity" {
   capabilities = ["read"]
 }
 EOF
}

resource "vault_policy" "application_identity" {
  name   = "application_identity"
  policy = <<EOF
 path "identity/oidc/token/application_identity" {
   capabilities = ["read"]
 }
 EOF
}

resource "vault_identity_oidc_key" "human_identity" {
  name      = "human_identity"
  algorithm = "RS256"
}

resource "vault_identity_oidc_role" "human_identity" {
  name      = "human_identity"
  template  = <<EOT
{
  "azp": {{identity.entity.metadata.spiffe_id}},
  "nbf": {{time.now}},
  "groups": {{identity.entity.groups.names}},
  "userinfo": {
    "name": {{identity.entity.name}},
    "email": {{identity.entity.metadata.email}},
    "role": {{identity.entity.metadata.role}},
    "team": {{identity.entity.metadata.team}}
    }
}
EOT
  client_id = local.human_audience
  key       = vault_identity_oidc_key.human_identity.name
  ttl       = 8 * 60 * 60 // 8 hours for human identity token
}

resource "vault_identity_oidc_key_allowed_client_id" "human_identity" {
  key_name          = vault_identity_oidc_key.human_identity.name
  allowed_client_id = vault_identity_oidc_role.human_identity.client_id
}

resource "vault_policy" "human-identity-token-policies" {
  name   = "human-identity-token-policies"
  policy = <<EOF
 path "identity/oidc/token/human_identity" {
   capabilities = ["read"]
 }
 EOF
}

# Not named "default": Vault creates a provider of that name itself, and a shared Vault may already use it.
resource "vault_identity_oidc_provider" "default" {
  name          = "spiffe"
  https_enabled = true
  issuer_host   = replace(replace(var.vault_url, "https://", ""), "http://", "")
  allowed_client_ids = [
    vault_identity_oidc_role.application_identity.client_id,
    vault_identity_oidc_role.human_identity.client_id,
    vault_identity_oidc_role.github_identity.client_id,
    vault_identity_oidc_role.github_artifactory.client_id
  ]
}

# The token a GitHub identity gets. Its audience is the service that verifies it.
resource "vault_identity_oidc_role" "github_identity" {
  name      = "github_identity"
  key       = vault_identity_oidc_key.application_identity.name
  client_id = var.github_token_audience
  ttl       = 3600

  template = <<EOT
{
  "azp": {{identity.entity.metadata.spiffe_id}},
  "nbf": {{time.now}},
  "github": {
    "owner": {{identity.entity.metadata.owner}},
    "repository": {{identity.entity.metadata.repo}}
  }
}
EOT
}

resource "vault_identity_oidc_key_allowed_client_id" "github_identity" {
  key_name          = vault_identity_oidc_key.application_identity.name
  allowed_client_id = vault_identity_oidc_role.github_identity.client_id
}

resource "vault_policy" "github_identity_token" {
  name   = "github-identity-token-policies"
  policy = <<EOF2
path "identity/oidc/token/github_identity" {
  capabilities = ["read"]
}
EOF2
}

# The token a GitHub identity trades to Artifactory for an access token. Same claims as github_identity, but its audience is Artifactory's
# provider (artifactory_token_audience), so a token meant for one service cannot be replayed at the other. Only identities that list the
# github-artifactory-token policy in their yaml (policies.identity_policies) can ask for it.
resource "vault_identity_oidc_role" "github_artifactory" {
  name      = "github_artifactory"
  key       = vault_identity_oidc_key.application_identity.name
  client_id = var.artifactory_token_audience
  ttl       = 300 # it is exchanged right away; a short life limits a leaked token

  template = <<EOT
{
  "azp": {{identity.entity.metadata.spiffe_id}},
  "nbf": {{time.now}},
  "github": {
    "owner": {{identity.entity.metadata.owner}},
    "repository": {{identity.entity.metadata.repo}}
  }
}
EOT
}

resource "vault_identity_oidc_key_allowed_client_id" "github_artifactory" {
  key_name          = vault_identity_oidc_key.application_identity.name
  allowed_client_id = vault_identity_oidc_role.github_artifactory.client_id
}

resource "vault_policy" "github_artifactory_token" {
  name   = "github-artifactory-token"
  policy = <<EOF2
path "identity/oidc/token/github_artifactory" {
  capabilities = ["read"]
}
EOF2
}
