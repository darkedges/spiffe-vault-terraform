output "superuser_token" {
  value       = vault_token.superuser.client_token
  sensitive   = true
  description = "The superuser token"
}