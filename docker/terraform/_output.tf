output "superuser_token" {
  value       = try(vault_token.superuser[0].client_token, null)
  sensitive   = true
  description = "The superuser token"
}