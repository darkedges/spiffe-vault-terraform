# Getting Tokens from Vault

## Prerequisites

Ensure Terraform has been applied to configure Vault:

```powershell
cd docker/terraform
docker-compose -f ../../docker-compose.yml run --rm -e VAULT_SKIP_VERIFY=true terraform apply -auto-approve
cd ../..
```

---

## AppRole Authentication

AppRole is the recommended method for machine-to-machine authentication. It automatically binds to the ChatBot identity and includes all metadata in OIDC tokens.

### PowerShell

```powershell
# Get AppRole credentials
$ROLE_ID = docker-compose exec -e VAULT_TOKEN=myroot -e VAULT_SKIP_VERIFY=true vault vault read -field=role_id auth/approle/role/ChatBot/role-id

$SECRET_ID = docker-compose exec -e VAULT_TOKEN=myroot -e VAULT_SKIP_VERIFY=true vault vault write -f -field=secret_id auth/approle/role/ChatBot/secret-id

# Login with AppRole to get a Vault token
$APPTOKEN = docker-compose exec -e VAULT_TOKEN=myroot -e VAULT_SKIP_VERIFY=true vault vault write -field=token auth/approle/login role_id="$ROLE_ID" secret_id="$SECRET_ID"

# Get OIDC token (includes metadata: business_unit, environment, spiffe_id)
$OIDC_TOKEN = docker-compose exec -e VAULT_TOKEN="$APPTOKEN" -e VAULT_SKIP_VERIFY=true vault vault read -field=token identity/oidc/token/application_identity

Write-Host "OIDC Token: $OIDC_TOKEN"
```

### Token Payload Example

The resulting OIDC token includes complete identity metadata. The SPIFFE ID is in `azp`; `sub` is Vault's entity id (Vault does not allow a role
template to set `sub`), so this is a SPIFFE-formatted OIDC token and not a strict JWT-SVID:

```json
{
  "appinfo": {
    "business_unit": "engineering",
    "environment": "production"
  },
  "aud": "spiffe://darkedges.au/gateway",
  "azp": "spiffe://vault/application/production/engineering/ChatBot",
  "exp": 1764848993,
  "groups": [
    "ChatBot group"
  ],
  "iat": 1764762593,
  "iss": "https://vault-oidc.darkedges.com/v1/identity/oidc",
  "namespace": "root",
  "nbf": 1764762593,
  "sub": "ea0e0006-d4f5-cbde-3cb6-c013d4dba5f2"
}
```

---

## Certificate Authentication

For environments where AppRole is not available, you can authenticate using client certificates issued by Vault''s PKI engine.

### Issue a Certificate

```powershell
# Issue a certificate for ChatBot
$output = docker-compose exec -e VAULT_TOKEN=myroot -e VAULT_SKIP_VERIFY=true vault vault write -format=json pki_intermediate/issue/machine-id common_name="chatbot.machine-id.chatbot.demo" ttl="1h"
$CERT_RESPONSE = $output | ConvertFrom-Json

# Extract and save certificate, private key, and CA chain
$CERT_RESPONSE.data.certificate | Out-File -FilePath "cert.pem" -Encoding UTF8
$CERT_RESPONSE.data.private_key | Out-File -FilePath "key.pem" -Encoding UTF8
$CERT_RESPONSE.data.ca_chain | Out-File -FilePath "ca-chain.pem" -Encoding UTF8

Write-Host "Certificate saved: cert.pem"
Write-Host "Private key saved: key.pem"
Write-Host "CA chain saved: ca-chain.pem"
```

### Get OIDC Token Using Certificate

```powershell
# Use the issued certificate to get a Vault token
# Note: The certificate auth method automatically binds to the ChatBot entity

$CERT_TOKEN = docker-compose exec -e VAULT_ADDR=https://vault:8200 -e VAULT_SKIP_VERIFY=true vault vault write -field=token auth/cert/login cert_name="chatbot.machine-id.chatbot.demo"

# Get OIDC token using the certificate-authenticated token
$OIDC_TOKEN = docker-compose exec -e VAULT_TOKEN="$CERT_TOKEN" -e VAULT_SKIP_VERIFY=true vault vault read -field=token identity/oidc/token/application_identity

Write-Host "OIDC Token (via Certificate): $OIDC_TOKEN"
```

The certificate auth method also includes full identity metadata in the OIDC token since the certificate is bound to the ChatBot entity.
