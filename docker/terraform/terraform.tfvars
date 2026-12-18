# Terraform variables file
# Customize these values for your environment

auth_methods_config = {
  enable_userpass = true
  enable_approle  = true
}

secrets_engines_config = {
  enable_kv_v2 = true
}
