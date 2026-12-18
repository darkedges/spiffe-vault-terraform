# GitHub Actions to SPIFFE: a workflow proves itself with its GitHub OIDC token, Vault checks the claims, and the workflow gets a
# Vault token for the GitHub identity it is bound to (identities/github_*.yaml). That token can then ask for the identity's SPIFFE tokens:
#   identity/oidc/token/github_identity     an OIDC token whose azp is the SPIFFE ID
#   pki_intermediate/sign/spiffe-svid       an X.509-SVID for a key the workflow generated, whose only URI SAN is the SPIFFE ID
# No secret is stored in GitHub: the workflow's identity is the credential.
#
# identities/github_<name>.yaml:
#   identity:        name, owner, repo           spiffe://<trust domain>/github/<owner>/<repo>
#   authentication:  ref          default refs/heads/main
#                    environment  a GitHub deployment environment; when set it is required instead of the ref

locals {
  github_bindings = {
    for k, v in local.github_identities_map :
    k => {
      repo        = "${v.identity.owner}/${v.identity.repo}"
      ref         = try(v.authentication.ref, "refs/heads/main")
      environment = try(v.authentication.environment, "")
    }
  }
}

resource "vault_jwt_auth_backend" "github_actions" {
  count              = length(local.github_bindings) > 0 ? 1 : 0
  path               = "github-actions"
  description        = "GitHub Actions OIDC"
  oidc_discovery_url = var.github_actions_issuer
  bound_issuer       = var.github_actions_issuer
}

resource "vault_jwt_auth_backend_role" "github_actions" {
  for_each  = local.github_bindings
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
  for_each       = local.github_bindings
  name           = each.value.repo
  mount_accessor = vault_jwt_auth_backend.github_actions[0].accessor
  canonical_id   = vault_identity_entity.github[each.key].id
}
