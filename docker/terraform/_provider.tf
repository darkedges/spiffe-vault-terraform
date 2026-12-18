terraform {
  required_version = ">= 1.2"
  required_providers {
    vault = {
      source  = "hashicorp/vault"
      version = "~> 3.0"
    }
  }
}

# address, token and skip_tls_verify come from VAULT_ADDR, VAULT_TOKEN and VAULT_SKIP_VERIFY unless a variable is set.
provider "vault" {
  address         = var.vault_address
  token           = var.vault_token
  skip_tls_verify = var.skip_tls_verify
}
