# Vault SPIFFE + OIDC Configuration

## OIDC Role Added

An OIDC authentication role has been configured for SPIFFE identity issuance. This allows users to authenticate using OpenID Connect providers and request SPIFFE certificates.

### Configuration Details

**OIDC Authentication Method:**

- **Path**: `oidc`
- **Discovery URL**: https://accounts.google.com (update to your provider)
- **Client ID**: your-client-id.apps.googleusercontent.com (update with your credentials)
- **Client Secret**: Configured in Terraform (update with your credentials)

**OIDC Role for SPIFFE:**

- **Role Name**: `spiffe-oidc`
- **Token TTL**: 1 hour
- **Token Max TTL**: 24 hours
- **User Claim**: `sub` (subject claim from OIDC provider)
- **Allowed Redirect URIs**:
  - `http://localhost:8250/oidc/callback`
  - `http://127.0.0.1:8250/oidc/callback`
- **Policies**: `spiffe-workload` (same as AppRole)

### Customizing OIDC Configuration

To use your own OIDC provider, update these values in `docker/terraform/main.tf`:

```terraform
resource "vault_generic_endpoint" "oidc_config" {
  depends_on           = [vault_auth_backend.oidc]
  path                 = "auth/oidc/config"
  ignore_absent_fields = true
  data_json = jsonencode({
    oidc_discovery_url = "https://your-provider.com/.well-known/openid-configuration"
    oidc_client_id     = "your-actual-client-id"
    oidc_client_secret = "your-actual-client-secret"
    default_role       = "spiffe-oidc"
  })
}
```

Then apply with:

```bash
cd docker
docker-compose run --entrypoint sh terraform -c "terraform apply -auto-approve"
```

### OIDC Authentication Flow

1. **Initiate Login**:

   ```bash
   vault login -method=oidc role=spiffe-oidc
   ```

2. **Browser Opens**: Vault will open your OIDC provider's login page

3. **Authenticate**: Log in with your OIDC credentials

4. **Token Issued**: Vault issues a token with `spiffe-workload` policy

5. **Request Certificate**: Use the token to request a SPIFFE certificate:

   ```bash
   vault write pki_int/issue/spiffe-workload \
     common_name=my-workload.vault.spiffe
   ```

### Supported OIDC Providers

The OIDC configuration works with any OpenID Connect compliant provider:

- **Google** (currently configured)
- **Azure AD / Microsoft Entra ID**
- **Okta**
- **Auth0**
- **Keycloak**
- **GitLab**
- **GitHub** (with OIDC providers)
- Any OAuth2/OIDC compliant identity provider

### Configuration for Common Providers

#### Azure AD

```hcl
oidc_discovery_url = "https://login.microsoftonline.com/{tenant-id}/v2.0/.well-known/openid-configuration"
oidc_client_id     = "your-app-id"
oidc_client_secret = "your-secret"
```

#### Okta

```hcl
oidc_discovery_url = "https://{okta-domain}/.well-known/openid-configuration"
oidc_client_id     = "your-client-id"
oidc_client_secret = "your-client-secret"
```

#### GitLab

```hcl
oidc_discovery_url = "https://gitlab.com/.well-known/openid-configuration"
oidc_client_id     = "your-app-id"
oidc_client_secret = "your-app-secret"
```

### Policy Behavior

When a user authenticates via OIDC with the `spiffe-oidc` role, they receive:

- Token TTL: 1 hour
- Policies: `spiffe-workload`
- Capabilities:
  - Request SPIFFE certificates from `pki_int/issue/spiffe-workload`
  - Read certificate information
  - Read CA certificate chains
  - Read SPIFFE configuration
  - Renew their own tokens

### Troubleshooting

**OIDC Login Fails**:

- Verify the OIDC provider's discovery URL
- Check client ID and client secret
- Ensure redirect URI is registered in the OIDC provider

**Bound Audiences Mismatch**:

- Update `bound_audiences` in the role to match your OIDC client ID
- Current: `your-client-id.apps.googleusercontent.com`

**Token Not Issued**:

- Verify the OIDC provider returns the correct user claim
- Check policy permissions
- Review Vault logs

### Viewing OIDC Configuration

```bash
# View OIDC auth method
cd docker
docker-compose run --entrypoint sh terraform -c "terraform output oidc_path"

# View OIDC role name
docker-compose run --entrypoint sh terraform -c "terraform output oidc_role_name"

# View full OIDC configuration
docker-compose run --entrypoint sh terraform -c "terraform output oidc_configuration"

# Check Vault status
docker-compose exec vault vault auth list
docker-compose exec vault vault read auth/oidc/role/spiffe-oidc
```

### Security Considerations

- **Redirect URIs**: Ensure only trusted URIs are configured
- **Client Secret**: Keep client secret secure; never commit to version control
- **User Claims**: Verify you're using the correct claim field from your provider
- **Token TTL**: Adjust token TTL based on your security requirements
- **Bound Audiences**: Restrict role access to specific OIDC client IDs

### Next Steps

1. Register a new application in your OIDC provider
2. Obtain client ID and secret
3. Update the OIDC configuration in Terraform
4. Apply the configuration
5. Test OIDC authentication: `vault login -method=oidc role=spiffe-oidc`
