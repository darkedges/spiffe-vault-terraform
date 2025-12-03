# HashiCorp Vault PKI & Identity Management System

This project provides an enterprise-grade PKI (Public Key Infrastructure) and identity management system using HashiCorp Vault, configured via Terraform and orchestrated with Docker Compose.

Full Credit to <https://github.com/ausmartway/vault-config-as-code> which did a much better job of implementing this.

## Features

- **Two-Tier PKI Hierarchy**: Self-signed root CA with multiple intermediate CAs for certificate issuance
- **SPIFFE Identity System**: Automated identity federation with OIDC token generation
- **AppRole Authentication**: Machine identity authentication for applications
- **Certificate Management**: Automated certificate issuance with configurable TTLs and roles
- **Identity Groups**: Hierarchical identity management for humans and applications
- **YAML-Driven Configuration**: Declarative identity, application, and PKI role definitions

## Project Structure

```text
.
├── docker-compose.yml          # Docker Compose orchestration
└── docker/terraform/
    ├── _provider.tf            # Vault provider configuration
    ├── _variables.tf           # Input variables
    ├── _data.tf                # YAML file loading and parsing
    ├── _outputs.tf             # Output values
    ├── main.tf                 # PKI infrastructure (Root & Intermediate CAs)
    ├── identities.tf           # Identity entity creation
    ├── identity_groups.tf      # Identity group management
    ├── identity_tokens.tf      # OIDC token configuration
    ├── pkiroles.tf             # PKI certificate roles
    ├── pki-auth.tf             # PKI authentication backend
    ├── applications.tf         # Application configuration
    ├── identities/             # Identity YAML definitions
    │   ├── human_*.yaml        # Human identity configs
    │   └── application_*.yaml  # Application identity configs
    ├── identity_groups/        # Identity group YAML definitions
    ├── pkiroles/               # PKI role YAML definitions
    └── pki-auth-roles/         # PKI auth role YAML definitions
```

## Architecture Overview

### PKI Infrastructure

**Root CA (`pki_root`)**

- **TTL**: 10 years
- **Purpose**: Root certificate authority for signing intermediate CAs
- **Organization**: DarkEdges, AI Engineering ANZ
- **Algorithm**: RSA 2048-bit

**Intermediate CAs (`pki_intermediate`)**

- **Default Issuer**: 2-year validity, signs certificates with 31-day default TTL
- **Alt Issuer**: 3-year validity, alternative signing authority
- **Max Certificate TTL**: 13 months
- **Purpose**: Issue end-entity certificates via configured roles

### Identity System

### Human Identities

- Metadata: name, role, team, email
- SPIFFE ID format: `spiffe://vault/human/{role}/{team}/{name}`
- OIDC token TTL: 8 hours
- Authentication: PKI certificates or GitHub (when enabled)

### Application Identities

- Metadata: name, environment, business_unit
- SPIFFE ID format: `spiffe://vault/application/{environment}/{business_unit}/{name}`
- OIDC token TTL: 24 hours
- Authentication: PKI certificates or AppRole

### OIDC Token Generation

### Application Identity Tokens

- **Key**: `dev.vault.macquarie.com` (RS256, 24h rotation)
- **Client ID**: `spiffe://vault.darkedges.au/gateway`
- **Claims**: azp (SPIFFE ID), groups, business_unit, environment
- **TTL**: 24 hours

### Human Identity Tokens

- **Key**: `human_identity` (RS256)
- **Client ID**: `spiffe://kgateway`
- **Claims**: azp (SPIFFE ID), groups, name, email, role, team
- **TTL**: 8 hours

## Prerequisites

- Docker and Docker Compose
- No need to install Terraform locally (runs in container)

## Quick Start

### 1. Start Vault

```bash
docker-compose up -d
```

Vault will be available at:

- **UI**: <http://localhost:8200/ui>
- **Token**: `myroot`
- **API**: <http://localhost:8200>

### 2. Apply Terraform Configuration

Initialize and apply the Terraform configuration:

```bash
docker-compose run --rm terraform init
docker-compose run --rm terraform apply --auto-approve
```

This creates:

- Root and intermediate PKI infrastructure
- AppRole authentication backend
- Identity entities (humans and applications)
- Identity groups
- OIDC token providers
- PKI certificate roles

### 3. Verify Setup

Check Vault status:

```bash
docker-compose exec vault vault status
```

List authentication methods:

```bash
docker-compose exec vault vault auth list
```

List PKI secrets engines:

```bash
docker-compose exec vault vault secrets list | grep pki
```

## Configuration

### Identity Configuration

Create identity definitions in YAML format:

**Human Identity** (`identities/human_<name>.yaml`):

```yaml
metadata:
  version: "1.0.0"
  created_date: "2025-12-03"
  description: "Human user identity"

identity:
  name: "Nicholas Irving"
  email: "nirving@darkedges.com"
  role: "engineer"
  team: "platform"

authentication:
  pki: "nirving.machine-id.human.demo"  # Optional PKI cert name
  # github: "nirving"                    # Optional GitHub username

policies:
  identity_policies:
    - "human-identity-token-policies"
```

**Application Identity** (`identities/application_<name>.yaml`):

```yaml
metadata:
  version: "1.0.0"
  created_date: "2025-12-03"
  description: "ChatBot Application Identity"

identity:
  name: "ChatBot"
  contact: "nirving@darkedges.com"
  environment: "production"
  business_unit: "engineering"

authentication:
  pki: "chatbot.machine-id.chatbot.demo"

policies:
  identity_policies:
    - "application-identity-token-policies"
```

### Identity Group Configuration

Group identities together (`identity_groups/<group_name>.yaml`):

```yaml
name: ChatBot group
contact: nirving@darkedges.com
human_identities:
  - Nicholas Irving
application_identities:
  - ChatBot
sub_groups: []
identity_group_policies: 
  - chatbot-production-secret-consumer
```

### PKI Role Configuration

Define certificate issuance roles (`pkiroles/<role_name>.yaml`):

```yaml
name: "web-server"
backend: "pki_intermediate"
ttl: 2592000      # 30 days
maxttl: 7776000   # 90 days
allowed_domains:
  - "example.com"
  - "*.example.com"
allow_any_name: false
ou: "Engineering"
organization: "DarkEdges"
country: "AU"
locality: "Sydney"
province: "NSW"
street_address: ""
postal_code: ""
```

## Usage Examples

### Requesting OIDC Identity Tokens

#### For Applications

Authenticate with AppRole and request an application identity token:

```bash
# 1. Login with AppRole (assumes ChatBot entity exists)
VAULT_TOKEN=$(docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault write -field=token auth/approle/login \
  role_id="<role-id>" \
  secret_id="<secret-id>")

# 2. Request OIDC token for application identity
docker-compose exec -e VAULT_TOKEN=$VAULT_TOKEN vault \
  vault read -field=token identity/oidc/token/application_identity
```

The token will contain:

```json
{
  "azp": "spiffe://vault/application/production/engineering/ChatBot",
  "nbf": 1701648000,
  "groups": ["ChatBot group"],
  "appinfo": {
    "business_unit": "engineering",
    "environment": "production"
  }
}
```

#### For Humans

Authenticate with PKI certificate and request a human identity token:

```bash
# 1. Login with PKI certificate (client cert authentication)
VAULT_TOKEN=$(docker-compose exec vault vault login -method=cert \
  -client-cert=/path/to/cert.pem \
  -client-key=/path/to/key.pem \
  -field=token)

# 2. Request OIDC token for human identity  
docker-compose exec -e VAULT_TOKEN=$VAULT_TOKEN vault \
  vault read -field=token identity/oidc/token/human_identity
```

The token will contain:

```json
{
  "azp": "spiffe://vault/human/engineer/platform/Nicholas Irving",
  "nbf": 1701648000,
  "groups": ["ChatBot group"],
  "userinfo": {
    "name": "Nicholas Irving",
    "email": "nirving@darkedges.com",
    "role": "engineer",
    "team": "platform"
  }
}
```

### Issuing PKI Certificates

#### List Available Certificate Roles

```bash
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault list pki_intermediate/roles
```

#### Request a Certificate

```bash
# Request certificate from a PKI role
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault write pki_intermediate/issue/<role-name> \
  common_name="app.example.com" \
  ttl="720h"
```

Response includes:

- `certificate`: PEM-encoded certificate
- `issuing_ca`: Intermediate CA certificate
- `ca_chain`: Full certificate chain
- `private_key`: Private key (if generated)
- `serial_number`: Certificate serial number

#### Download Certificate Bundle

```bash
# Get certificate and save to files
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault write -format=json pki_intermediate/issue/web-server \
  common_name="app.example.com" \
  ttl="720h" | \
  jq -r '.data.certificate' > cert.pem

# Get private key
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault write -format=json pki_intermediate/issue/web-server \
  common_name="app.example.com" \
  ttl="720h" | \
  jq -r '.data.private_key' > key.pem

# Get CA chain
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault write -format=json pki_intermediate/issue/web-server \
  common_name="app.example.com" \
  ttl="720h" | \
  jq -r '.data.ca_chain[]' > ca-chain.pem
```

### Certificate Revocation

#### Revoke a Certificate

```bash
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault write pki_intermediate/revoke \
  serial_number="<serial-number>"
```

#### Retrieve CRL (Certificate Revocation List)

```bash
# Get CRL in PEM format
curl http://localhost:8200/v1/pki_intermediate/crl

# Get CRL via Vault CLI
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault read pki_intermediate/cert/crl
```

### Managing Identities

#### List All Entities

```bash
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault list identity/entity/id
```

#### Read Entity Details

```bash
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault read identity/entity/name/<entity-name>
```

#### List Identity Groups

```bash
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault list identity/group/id
```

### Viewing PKI Information

#### Get Root CA Certificate

```bash
# Download root CA certificate
curl http://localhost:8200/v1/pki_root/ca/pem > root-ca.pem

# View certificate details
openssl x509 -in root-ca.pem -text -noout
```

#### Get Intermediate CA Certificate

```bash
# Download intermediate CA certificate
curl http://localhost:8200/v1/pki_intermediate/ca/pem > intermediate-ca.pem

# View certificate details
openssl x509 -in intermediate-ca.pem -text -noout
```

#### List Issuers

```bash
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault list pki_intermediate/issuers
```

#### Read Issuer Details

```bash
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault read pki_intermediate/issuer/default-issuer
```

### OIDC Token Verification

To verify an OIDC token:

```bash
# Get the JWKS (JSON Web Key Set) for token verification
curl http://localhost:8200/v1/identity/oidc/.well-known/keys

# Decode token (requires jwt-cli or similar)
echo "<token>" | jwt decode -

# Verify token signature using JWKS
# Use a JWT library in your application to verify:
# 1. Token signature matches JWKS
# 2. Token not expired (exp claim)
# 3. Token not used before valid time (nbf claim)
# 4. Issuer matches expected value
```

## Managing the System

### Adding New Identities

1. Create YAML file in `docker/terraform/identities/`
2. Apply Terraform:

   ```bash
   docker-compose run --rm terraform apply --auto-approve
   ```

### Adding New PKI Roles

1. Create YAML file in `docker/terraform/pkiroles/`
2. Apply Terraform:

   ```bash
   docker-compose run --rm terraform apply --auto-approve
   ```

### Updating Configuration

After modifying any YAML configuration files:

```bash
# Review changes
docker-compose run --rm terraform plan

# Apply changes
docker-compose run --rm terraform apply --auto-approve
```

### Rotating Certificates

The PKI infrastructure automatically handles certificate rotation within configured TTLs. To force rotation:

```bash
# Re-apply Terraform (will regenerate certificates if needed)
docker-compose run --rm terraform apply --auto-approve
```

## API Integration Examples

### Python Example: Request Application OIDC Token

```python
import hvac
import json

# Initialize Vault client
client = hvac.Client(url='http://localhost:8200')

# Authenticate with AppRole
client.auth.approle.login(
    role_id='<role-id>',
    secret_id='<secret-id>'
)

# Request OIDC token for application identity
response = client.read('identity/oidc/token/application_identity')
oidc_token = response['data']['token']

# Decode token (JWT)
import jwt
decoded = jwt.decode(oidc_token, options={"verify_signature": False})
print(json.dumps(decoded, indent=2))
```

### Python Example: Issue PKI Certificate

```python
import hvac

client = hvac.Client(url='http://localhost:8200', token='myroot')

# Issue certificate
response = client.write(
    'pki_intermediate/issue/web-server',
    common_name='app.example.com',
    ttl='720h'
)

certificate = response['data']['certificate']
private_key = response['data']['private_key']
ca_chain = response['data']['ca_chain']

# Save to files
with open('cert.pem', 'w') as f:
    f.write(certificate)
with open('key.pem', 'w') as f:
    f.write(private_key)
with open('ca-chain.pem', 'w') as f:
    f.write('\n'.join(ca_chain))
```

### cURL Example: Request OIDC Token

```bash
# Login with AppRole
VAULT_TOKEN=$(curl -s \
  -X POST \
  -d '{"role_id":"<role-id>","secret_id":"<secret-id>"}' \
  http://localhost:8200/v1/auth/approle/login | \
  jq -r '.auth.client_token')

# Get OIDC token
curl -s \
  -H "X-Vault-Token: $VAULT_TOKEN" \
  http://localhost:8200/v1/identity/oidc/token/application_identity | \
  jq -r '.data.token'
```

### Go Example: Request Certificate

```go
package main

import (
    "fmt"
    "github.com/hashicorp/vault/api"
)

func main() {
    config := api.DefaultConfig()
    config.Address = "http://localhost:8200"
    
    client, err := api.NewClient(config)
    if err != nil {
        panic(err)
    }
    
    client.SetToken("myroot")
    
    // Issue certificate
    data := map[string]interface{}{
        "common_name": "app.example.com",
        "ttl":        "720h",
    }
    
    secret, err := client.Logical().Write(
        "pki_intermediate/issue/web-server",
        data,
    )
    if err != nil {
        panic(err)
    }
    
    fmt.Printf("Certificate: %s\n", secret.Data["certificate"])
    fmt.Printf("Private Key: %s\n", secret.Data["private_key"])
}
```

## Cleanup

### Stop and Remove Containers

```bash
docker-compose down
```

### Remove Volumes (Delete All Data)

```bash
docker-compose down -v
```

### Destroy Terraform Resources

```bash
docker-compose run --rm terraform destroy --auto-approve
docker-compose down -v
```

## Troubleshooting

### Vault Not Ready

If Terraform fails due to Vault not being ready:

```bash
# Check Vault status
docker-compose exec vault vault status

# Check health
curl http://localhost:8200/v1/sys/health

# View logs
docker-compose logs vault
```

### Terraform State Issues

If Terraform state is corrupted:

```bash
# List state resources
docker-compose run --rm terraform state list

# Remove specific resource from state
docker-compose run --rm terraform state rm <resource-address>

# Import existing resource
docker-compose run --rm terraform import <resource-address> <resource-id>
```

### Certificate Chain Validation

Verify certificate chain:

```bash
# Download certificates
curl http://localhost:8200/v1/pki_root/ca/pem > root.pem
curl http://localhost:8200/v1/pki_intermediate/ca/pem > intermediate.pem

# Verify chain
openssl verify -CAfile root.pem intermediate.pem
```

### OIDC Token Issues

If OIDC tokens fail to generate:

```bash
# Verify entity exists
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault read identity/entity/name/<entity-name>

# Check OIDC role configuration
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault read identity/oidc/role/application_identity

# Verify key configuration
docker-compose exec -e VAULT_TOKEN=myroot vault \
  vault read identity/oidc/key/dev.vault.macquarie.com
```

### Container Logs

View detailed output:

```bash
docker-compose logs vault
docker-compose logs terraform
docker-compose logs -f  # Follow logs
```

## Configuration Reference

### Environment Variables

Key variables in `docker/terraform/_variables.tf`:

| Variable        | Default                      | Description                         |
| --------------- | ---------------------------- | ----------------------------------- |
| `vault_address` | `http://vault:8200`          | Vault server address (internal)     |
| `vault_token`   | `myroot`                     | Root token (dev mode only)          |
| `vault_url`     | `https://vault.darkedges.au` | Public Vault URL for OIDC issuer    |
| `environment`   | (required)                   | Environment name (dev/staging/prod) |

### PKI Configuration

**Root CA:**

- **Path**: `pki_root`
- **TTL**: 10 years
- **Default Lease**: 13 months
- **Max Lease**: 3 years

**Intermediate CA:**

- **Path**: `pki_intermediate`
- **TTL**: 2-3 years (default vs alt issuer)
- **Default Lease**: 31 days
- **Max Lease**: 13 months

### SPIFFE ID Format

**Human Identities:**

```
spiffe://vault/human/{role}/{team}/{name}
```

**Application Identities:**

```
spiffe://vault/application/{environment}/{business_unit}/{name}
```

## Security Notes

⚠️ **This configuration is for development/testing only!**

**Development-Only Settings:**

- Root token is hardcoded (`myroot`)
- TLS is disabled
- Vault runs in dev mode (in-memory storage)
- No audit logging enabled
- Permissive certificate validation

**For Production Deployment:**

1. **Enable TLS/HTTPS**
   - Use proper TLS certificates
   - Configure mutual TLS for authentication
   - Update `vault_url` to use HTTPS

2. **Secure Token Management**
   - Use proper authentication backends (LDAP, OIDC, etc.)
   - Implement token rotation policies
   - Never hardcode root tokens

3. **Enable Audit Logging**

   ```bash
   vault audit enable file file_path=/vault/logs/audit.log
   ```

4. **High Availability**
   - Use Consul or integrated storage backend
   - Deploy multiple Vault instances
   - Implement proper backup/recovery procedures

5. **Seal/Unseal Configuration**
   - Use auto-unseal with cloud KMS
   - Implement proper seal key management
   - Configure seal migration strategies

6. **Network Security**
   - Restrict Vault access via firewall rules
   - Use private networks for inter-service communication
   - Implement proper egress/ingress controls

7. **PKI Security**
   - Store root CA offline after initial setup
   - Implement certificate monitoring and alerting
   - Configure CRL/OCSP for revocation checking
   - Use shorter TTLs for leaf certificates

8. **Identity Security**
   - Implement multi-factor authentication
   - Use principle of least privilege for policies
   - Regular entity and group audits
   - Implement identity lifecycle management

## Advanced Topics

### Custom OIDC Claims

Modify `identity_tokens.tf` to customize token claims:

```terraform
resource "vault_identity_oidc_role" "custom" {
  name      = "custom_role"
  key       = vault_identity_oidc_key.application_identity.name
  client_id = "spiffe://custom"
  ttl       = 3600
  
  template = <<EOT
{
  "custom_claim": "value",
  "entity_id": {{identity.entity.id}},
  "entity_name": {{identity.entity.name}},
  "groups": {{identity.entity.groups.names}}
}
EOT
}
```

### Multi-Environment Setup

Use workspaces or separate state files:

```bash
# Create workspace
docker-compose run --rm terraform workspace new production

# Select workspace
docker-compose run --rm terraform workspace select production

# Apply with environment variable
docker-compose run --rm -e TF_VAR_environment=production terraform apply
```

### Certificate Rotation Strategy

1. **Automated Rotation**: Configure certificate monitor to track expiration
2. **Gradual Rollout**: Issue new certificates before old ones expire
3. **Dual Issuers**: Use alt-issuer for seamless rotation

### Integrating with CI/CD

Example GitHub Actions workflow:

```yaml
name: Request Certificate
on: [push]
jobs:
  cert:
    runs-on: ubuntu-latest
    steps:
      - name: Get Certificate
        run: |
          VAULT_TOKEN=$(curl -s \
            -d '{"role_id":"${{ secrets.ROLE_ID }}","secret_id":"${{ secrets.SECRET_ID }}"}' \
            $VAULT_ADDR/v1/auth/approle/login | jq -r '.auth.client_token')
          
          curl -s -H "X-Vault-Token: $VAULT_TOKEN" \
            $VAULT_ADDR/v1/pki_intermediate/issue/ci-cd \
            -d '{"common_name":"ci.example.com","ttl":"1h"}' | \
            jq -r '.data.certificate' > cert.pem
```

## Documentation

- [HashiCorp Vault Documentation](https://www.vaultproject.io/docs)
- [Vault PKI Secrets Engine](https://www.vaultproject.io/docs/secrets/pki)
- [Vault Identity Secrets Engine](https://www.vaultproject.io/docs/secrets/identity)
- [SPIFFE Specification](https://github.com/spiffe/spiffe)
- [Terraform Vault Provider](https://registry.terraform.io/providers/hashicorp/vault/latest/docs)
- [OIDC Token Format](https://openid.net/specs/openid-connect-core-1_0.html)

## Contributing

When adding new identities or roles:

1. Create YAML files following the examples in `identities/`, `identity_groups/`, or `pkiroles/`
2. Run `terraform plan` to review changes
3. Apply with `terraform apply`
4. Update documentation as needed

## License

This configuration is provided as-is for development and testing purposes.

---

**Organization**: DarkEdges - AI Engineering ANZ  
**Contact**: <nirving@darkedges.com>  
**Version**: 1.0.0  
**Last Updated**: December 2025
