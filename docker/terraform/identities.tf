resource "vault_identity_entity" "human" {
  for_each = local.human_identities_map
  name     = each.key
  policies = concat([for i in each.value.policies.identity_policies : i], ["human-identity-token-policies", "spiffe-svid-issue"])
  metadata = {
    role      = each.value.identity.role
    team      = each.value.identity.team
    spiffe_id = local.human_spiffe_ids[each.key]
  }

  lifecycle {
    precondition {
      condition = alltrue([
        for segment in [each.value.identity.role, each.value.identity.team, local.human_spiffe_name[each.key]] :
        can(regex(local.spiffe_segment, segment)) && segment != "." && segment != ".."
      ])
      error_message = "A human SPIFFE ID path segment (role, team, spiffe_name) may only use letters, digits, '.', '-' and '_' (SPIFFE-ID: Path)."
    }
  }
}

resource "vault_identity_entity" "application" {
  for_each = local.application_identities_map
  name     = each.key
  policies = concat([for i in each.value.policies.identity_policies : i], ["spiffe-svid-issue"])
  metadata = {
    environment   = each.value.identity.environment
    business_unit = each.value.identity.business_unit
    spiffe_id     = local.application_spiffe_ids[each.key]
  }

  lifecycle {
    precondition {
      condition = alltrue([
        for segment in [each.value.identity.environment, each.value.identity.business_unit, each.value.identity.name] :
        can(regex(local.spiffe_segment, segment)) && segment != "." && segment != ".."
      ])
      error_message = "An application SPIFFE ID path segment (environment, business_unit, name) may only use letters, digits, '.', '-' and '_' (SPIFFE-ID: Path)."
    }
  }
}

resource "vault_identity_entity_alias" "app_pki" {
  for_each       = local.app_with_pki
  mount_accessor = vault_auth_backend.cert.accessor
  canonical_id   = vault_identity_entity.application[each.key].id
  name           = each.value.authentication.pki
}

resource "vault_identity_entity_alias" "pki" {
  for_each       = local.human_with_pki
  mount_accessor = vault_auth_backend.cert.accessor
  canonical_id   = vault_identity_entity.human[each.key].id
  name           = each.value.authentication.pki
}

# resource "vault_identity_entity_alias" "github" {
#   for_each       = local.human_with_github
#   mount_accessor = vault_github_auth_backend.darkedges.accessor
#   canonical_id   = vault_identity_entity.human[each.key].id
#   name           = each.value.authentication.github
# }

# resource "vault_identity_entity_alias" "pki" {
#   for_each       = local.human_with_pki
#   mount_accessor = vault_auth_backend.cert.accessor
#   canonical_id   = vault_identity_entity.human[each.key].id
#   name           = each.value.authentication.pki
# }
# A GitHub workload: a repository whose workflows may exchange their GitHub OIDC token for this identity.
resource "vault_identity_entity" "github" {
  for_each = local.github_identities_map
  name     = "github-${each.key}"
  policies = concat([for i in try(each.value.policies.identity_policies, []) : i], ["github-identity-token-policies", "spiffe-svid-issue"])
  metadata = {
    owner     = each.value.identity.owner
    repo      = each.value.identity.repo
    spiffe_id = local.github_spiffe_ids[each.key]
  }

  lifecycle {
    precondition {
      condition = alltrue([
        for segment in [each.value.identity.owner, each.value.identity.repo] :
        can(regex(local.spiffe_segment, segment)) && segment != "." && segment != ".."
      ])
      error_message = "A GitHub owner and repository may only use letters, digits, '.', '-' and '_', which is also what GitHub allows (SPIFFE-ID: Path)."
    }
  }
}
