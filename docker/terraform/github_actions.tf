# GitHub Actions to SPIFFE: a workflow proves itself with its GitHub OIDC token, Vault checks the claims, and the workflow
# gets a Vault token for the application entity it is bound to. That token can then ask for the entity's SPIFFE tokens:
#   identity/oidc/token/application_identity   an OIDC token whose azp is the SPIFFE ID
#   pki_intermediate/issue/spiffe-svid         an X.509-SVID whose only URI SAN is the SPIFFE ID
# No secret is stored in GitHub: the workflow's identity is the credential.
#
# An application identity opts in with  authentication.github_repo  (owner/name), and may narrow it with
#   authentication.github_ref          default refs/heads/main
#   authentication.github_environment  a GitHub deployment environment; when set it is required instead of the ref

locals {
  github_apps = {
    for k, v in local.app_with_github_repo :
    k => {
      repo        = v.authentication.github_repo
      ref         = try(v.authentication.github_ref, "refs/heads/main")
      environment = try(v.authentication.github_environment, "")
    }
  }
}

resource "vault_jwt_auth_backend" "github_actions" {
  count              = length(local.github_apps) > 0 ? 1 : 0
  path               = "github-actions"
  description        = "GitHub Actions OIDC"
  oidc_discovery_url = var.github_actions_issuer
  bound_issuer       = var.github_actions_issuer
}

resource "vault_jwt_auth_backend_role" "github_actions" {
  for_each  = local.github_apps
  backend   = vault_jwt_auth_backend.github_actions[0].path
  role_name = each.key
  role_type = "jwt"

  # The audience the workflow asked for. A token minted for another service is refused.
  bound_audiences = [var.github_actions_audience]

  # Exactly this repository, and exactly this ref or environment. Strings, not globs.
  bound_claims_type = "string"
  bound_claims = merge(
    { repository = each.value.repo },
    each.value.environment != "" ? { environment = each.value.environment } : { ref = each.value.ref }
  )

  # The alias name, so the entity is found from the repository.
  user_claim = "repository"

  # Short: the token is only a stepping stone to the SPIFFE token.
  token_ttl      = 600
  token_max_ttl  = 600
  token_policies = ["default"]
}

resource "vault_identity_entity_alias" "github_actions" {
  for_each       = local.github_apps
  name           = each.value.repo
  mount_accessor = vault_jwt_auth_backend.github_actions[0].accessor
  canonical_id   = vault_identity_entity.application[each.key].id
}
