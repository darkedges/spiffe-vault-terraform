variable "vault_address" {
  description = "The Vault server address"
  type        = string
  default     = "https://vault:8200"
}

variable "vault_token" {
  description = "The Vault root token"
  type        = string
  default     = "myroot"
  sensitive   = true
}

variable "skip_tls_verify" {
  description = "Skip TLS verification (for dev only)"
  type        = bool
  default     = true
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
  default     = "https://vault.darkedges.au"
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
  default     = "https://vault.darkedges.au"
}

variable "github_token_audience" {
  description = "Audience of the SPIFFE token a GitHub identity receives: the service that will verify it (the mTLS test application)."
  type        = string
  default     = "spiffe://darkedges.au/mtls-test-app"
}
