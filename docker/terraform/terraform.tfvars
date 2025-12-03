# Terraform variables file
# Customize these values for your environment

vault_address = "https://vault:8200"
vault_token   = "myroot"

auth_methods_config = {
  enable_userpass = true
  enable_approle  = true
}

secrets_engines_config = {
  enable_kv_v2 = true
}
