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