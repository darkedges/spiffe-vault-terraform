variable "vault_address" {
  description = "The Vault server address. Leave unset to use the VAULT_ADDR environment variable."
  type        = string
  default     = null
}

variable "vault_token" {
  description = "A Vault token. Leave unset to use the VAULT_TOKEN environment variable, which is how a real Vault is applied: a token never belongs in a file."
  type        = string
  default     = null
  sensitive   = true
}

variable "skip_tls_verify" {
  description = "Skip TLS verification (the dev container only: it sets VAULT_SKIP_VERIFY). Off by default."
  type        = bool
  default     = false
}

variable "auth_methods_config" {
  description = "Authentication methods configuration"
  type = object({
    enable_userpass = bool
    enable_approle  = bool
  })
  default = {
    enable_userpass = true
    enable_approle  = true
  }
}

variable "secrets_engines_config" {
  description = "Secrets engines configuration"
  type = object({
    enable_kv_v2 = bool
  })
  default = {
    enable_kv_v2 = true
  }
}

variable "vault_url" {
  description = "The URL of the Vault server"
  type        = string
  default     = "https://vault.internal.darkedges.com"
}

variable "environment" {
  type        = string
  description = "environment, no default value provided"
  default     = "production"
}

variable "trust_domain" {
  description = "SPIFFE trust domain (SPIFFE-ID spec: lower-case letters, digits, dots, dashes and underscores only, no port or user info). Every SPIFFE ID, certificate URI SAN and token audience is built from it."
  type        = string
  default     = "darkedges.au"

  validation {
    condition     = can(regex("^[a-z0-9._-]{1,255}$", var.trust_domain))
    error_message = "trust_domain must be 1-255 characters of a-z, 0-9, '.', '-' and '_' (SPIFFE-ID: Trust Domain)."
  }
}

variable "svid_ttl" {
  description = "Default lifetime of an X.509-SVID, in seconds. Short, because an SVID is not revoked, it expires."
  type        = number
  default     = 3600
}

variable "svid_max_ttl" {
  description = "Longest X.509-SVID a caller may ask for, in seconds."
  type        = number
  default     = 86400
}

variable "github_actions_issuer" {
  description = "Issuer of GitHub Actions OIDC tokens. Change it for GitHub Enterprise Server."
  type        = string
  default     = "https://token.actions.githubusercontent.com"
}

variable "github_actions_audience" {
  description = "The audience a workflow must ask for when it requests its OIDC token. Vault refuses a token minted for another audience."
  type        = string
  default     = "https://vault.internal.darkedges.com"
}

variable "github_token_audience" {
  description = "Audience of the SPIFFE token a GitHub identity receives: the service that will verify it (the mTLS test application)."
  type        = string
  default     = "spiffe://darkedges.au/mtls-test-app"
}

variable "create_superuser_token" {
  description = "Create the super-user policy and a 768-hour token with it. For the local dev Vault only: on a shared Vault leave it off."
  type        = bool
  default     = false
}

variable "create_application_kv" {
  description = "Create the per-application KV paths and AppRoles of the ausmartway/kv-for-application module. Not needed for SPIFFE; on a shared Vault leave it off."
  type        = bool
  default     = false
}

variable "approle_mount_path" {
  description = "Where the AppRole auth method for application identities is mounted. On a shared Vault use a path of its own, not the existing approle/."
  type        = string
  default     = "approle"
}

variable "cert_mount_path" {
  description = "Where the certificate auth method is mounted."
  type        = string
  default     = "cert"
}

variable "skip_config_files" {
  description = "YAML files under applications/, identities/, identity_groups/, pki-auth-roles/ and pkiroles/ to leave out, for example the demo identities on a shared Vault."
  type        = list(string)
  default     = []
}
