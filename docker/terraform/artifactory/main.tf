# Artifactory trusts Vault's identity tokens. A GitHub identity that lists an `artifactory:` block in its yaml gets one mapping:
# when the token's azp is the identity's SPIFFE ID, the workflow receives an access token scoped to that group, and nothing else.
#
# identities/github_<name>.yaml (the Vault module also needs `policies.identity_policies: [github-artifactory-token]`):
#   artifactory:
#     group: "ci-readers"        an Artifactory group that already exists with the permissions the workflow should have
#     priority: 10               optional, lower wins (default 100)

locals {
  files = fileset(var.identities_dir, "github_*.yaml")

  identities = {
    for f in local.files :
    yamldecode(file("${var.identities_dir}/${f}")).identity.name => yamldecode(file("${var.identities_dir}/${f}"))
    if can(yamldecode(file("${var.identities_dir}/${f}")).artifactory.group)
  }

  spiffe_ids = {
    for name, c in local.identities :
    name => "spiffe://${var.trust_domain}/github/${c.identity.owner}/${c.identity.repo}"
  }
}

# Artifactory fetches Vault's signing keys from <issuer_url>/.well-known/openid-configuration, over HTTPS, from the Artifactory server.
resource "platform_oidc_configuration" "vault" {
  name          = var.provider_name
  description   = "Vault identity tokens (SPIFFE)"
  issuer_url    = "${var.vault_url}/v1/identity/oidc"
  provider_type = "generic"
  audience      = var.token_audience
}

resource "platform_oidc_identity_mapping" "workload" {
  for_each = local.identities

  name          = "spiffe-${each.key}"
  description   = "SPIFFE identity ${local.spiffe_ids[each.key]}"
  provider_name = platform_oidc_configuration.vault.name
  priority      = try(each.value.artifactory.priority, 100)

  # Vault puts the SPIFFE ID in azp (it reserves sub). Every claim listed here must match.
  claims_json = jsonencode({
    azp = local.spiffe_ids[each.key]
  })

  token_spec = {
    scope      = "applied-permissions/groups:\"${each.value.artifactory.group}\""
    expires_in = var.token_expires_in
  }
}

output "spiffe_ids_with_access" {
  description = "SPIFFE ID to Artifactory group, for the identities that were given a mapping."
  value       = { for name, c in local.identities : local.spiffe_ids[name] => c.artifactory.group }
}

# Diagnostic only (var.github_control): GitHub's own OIDC tokens through JFrog's built-in GitHub provider type. It uses the same
# exchange endpoint and mapping machinery as the Vault provider, so if this works the platform and licence are fine.
resource "platform_oidc_configuration" "github_control" {
  count = var.github_control == null ? 0 : 1

  name          = "github-control"
  description   = "Control: GitHub Actions tokens, no Vault (diagnostic)"
  issuer_url    = "https://token.actions.githubusercontent.com"
  provider_type = "GitHub"
  organization  = var.github_control.organization
  audience      = var.artifactory_url
}

resource "platform_oidc_identity_mapping" "github_control" {
  count = var.github_control == null ? 0 : 1

  name          = "github-control"
  description   = "Control: one repository's main branch"
  provider_name = platform_oidc_configuration.github_control[0].name
  priority      = 1

  claims_json = jsonencode({
    repository = var.github_control.repository
    ref        = "refs/heads/main"
  })

  token_spec = {
    scope      = "applied-permissions/groups:\"${var.github_control.group}\""
    expires_in = var.token_expires_in
  }
}
