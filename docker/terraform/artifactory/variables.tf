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

variable "repository_access" {
  description = <<-EOT
    Groups that can read exactly one existing repository each: group name => repository key. For every entry the module creates the group and a
    permission giving it READ on that repository and nothing else. An identity's `artifactory.group` then points at such a group, so two workloads
    can each reach one repository and not the other. Empty = no groups or permissions are managed here (use groups that already exist).
  EOT
  type        = map(string)
  default     = {}
}
