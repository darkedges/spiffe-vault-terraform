variable "artifactory_url" {
  description = "Base URL of the JFrog Platform, for example https://artifactory.internal.darkedges.com"
  type        = string
}

variable "vault_url" {
  description = "Where Vault is. Its OIDC issuer is <vault_url>/v1/identity/oidc. Artifactory must reach it over HTTPS and trust its certificate."
  type        = string
  default     = "https://vault.internal.darkedges.com"
}

variable "trust_domain" {
  description = "SPIFFE trust domain. Must match the Vault module."
  type        = string
  default     = "darkedges.au"
}

variable "token_audience" {
  description = "Audience of the Vault token the workflow trades in. Must equal artifactory_token_audience of the Vault module."
  type        = string
  default     = "https://artifactory.internal.darkedges.com"
}

variable "provider_name" {
  description = "Name of the OIDC provider inside Artifactory."
  type        = string
  default     = "vault-spiffe"
}

variable "token_expires_in" {
  description = "Lifetime of the Artifactory access token a workflow gets, in seconds."
  type        = number
  default     = 900
}

variable "identities_dir" {
  description = "Where the GitHub identity files live (the Vault module's identities folder)."
  type        = string
  default     = "../identities"
}

variable "github_control" {
  description = "Also trust GitHub's own tokens for one repository, with JFrog's built-in GitHub provider type, and no Vault in the path. A diagnostic: if this works and the Vault provider does not, the problem is in how JFrog reads Vault's issuer, not in the platform or the licence. Turn it off afterwards."
  type = object({
    organization = string # the GitHub organisation (mandatory for the GitHub provider type)
    repository   = string # owner/name
    group        = string # an existing Artifactory group, as in the identity files
  })
  default = null
}
