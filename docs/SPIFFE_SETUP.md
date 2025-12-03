# Vault as SPIFFE Server Configuration

This document describes the SPIFFE (Secure Production Identity Framework For Everyone) setup configured via Terraform.

## Overview

Vault is configured as a complete SPIFFE identity server with:

- Root and intermediate PKI certificate authorities
- Workload certificate issuance
- AppRole-based workload authentication
- SPIFFE trust domain configuration

## Configuration Details

### Namespace Structure

```text
spiffe/                     # SPIFFE namespace
├── pki/                    # Root CA backend
├── pki_int/                # Intermediate CA backend (issues workload certificates)
├── approle/                # AppRole authentication method
└── secret/                 # Configuration storage
```

### Trust Domain

- **Trust Domain**: `vault.spiffe`
- **Root CA**: 87600 hours (10 years) validity
- **Intermediate CA**: 43800 hours (5 years) validity
- **Workload Certificates**: 72 hours validity

### PKI Configuration

#### Root CA

- **Path**: `spiffe/pki`
- **Common Name**: Vault SPIFFE Root CA
- **Organization**: Vault
- **Country**: US
- **OU**: SPIFFE

#### Intermediate CA

- **Path**: `spiffe/pki_int`
- **Common Name**: Vault SPIFFE Intermediate CA
- **Signed by**: Root CA
- **Used for**: Workload certificate issuance

#### Workload Certificate Role

- **Role Name**: `spiffe-workload`
- **Backend**: `spiffe/pki_int`
- **Key Type**: RSA 2048-bit
- **TTL**: 72 hours
- **Max TTL**: 720 hours
- **Allowed Names**: Any (flexible for workload identities)
- **Client/Server**: Both enabled

### Authentication

#### AppRole

- **Path**: `spiffe/approle`
- **Role**: `spiffe-workload`
- **Policy**: `spiffe-workload`
- **Secret ID TTL**: 24 hours
- **Token TTL**: 1 hour
- **Token Max TTL**: 24 hours

## Usage Guide

### 1. Start Vault with SPIFFE Configuration

```bash
cd docker
docker-compose up -d
```

Wait for Vault to be healthy, then apply Terraform:

```bash
docker-compose run terraform terraform apply -auto-approve
```

### 2. Retrieve SPIFFE Configuration

```bash
docker-compose run terraform terraform output spiffe_config
```

Output will show:

- Trust domain
- Namespace path
- PKI backend path
- Workload certificate role
- Certificate duration

### 3. Get AppRole Credentials

For workload authentication:

```bash
cd docker
ROLE_ID=$(docker-compose run -T terraform terraform output -raw spiffe_workload_role_id)
SECRET_ID=$(docker-compose run -T terraform terraform output -raw spiffe_workload_secret_id)

echo "Role ID: $ROLE_ID"
echo "Secret ID: $SECRET_ID"
```

### 4. Authenticate and Request Workload Certificate

#### Step 1: Login with AppRole

```bash
VAULT_ADDR=http://localhost:8200
VAULT_NAMESPACE=spiffe

TOKEN=$(curl \
  -X POST \
  -H "X-Vault-Namespace: $VAULT_NAMESPACE" \
  "$VAULT_ADDR/v1/auth/approle/login" \
  -d "{\"role_id\":\"$ROLE_ID\",\"secret_id\":\"$SECRET_ID\"}" \
  | jq -r '.auth.client_token')

echo "Token: $TOKEN"
```

#### Step 2: Request Workload Certificate

```bash
curl \
  -X POST \
  -H "X-Vault-Namespace: $VAULT_NAMESPACE" \
  -H "X-Vault-Token: $TOKEN" \
  "$VAULT_ADDR/v1/pki_int/issue/spiffe-workload" \
  -d '{
    "common_name": "my-workload.vault.spiffe",
    "ttl": "72h"
  }' | jq .
```

Response includes:

- `certificate`: Workload certificate (PEM)
- `private_key`: Private key (PEM)
- `ca_chain`: Certificate chain
- `serial_number`: Certificate serial
- `issuing_ca`: Issuing CA certificate

### 5. Verify Certificate

Extract and verify certificate:

```bash
# Save certificate to file
echo "$CERTIFICATE_PEM" > workload-cert.pem

# Verify certificate
openssl x509 -in workload-cert.pem -text -noout

# Verify signature
openssl verify -CAfile ca-chain.pem workload-cert.pem
```

### 6. Access SPIFFE Configuration Data

```bash
curl \
  -X GET \
  -H "X-Vault-Namespace: spiffe" \
  -H "X-Vault-Token: $TOKEN" \
  http://localhost:8200/v1/secret/data/config | jq .
```

## Policies

### `spiffe-workload` Policy

Permissions for workload processes:

- Read SPIFFE configuration
- Request workload certificates via `pki_int/issue/spiffe-workload`
- Read issued certificates
- Read CA certificate chain
- Renew tokens

```hcl
path "secret/data/config" {
  capabilities = ["read"]
}

path "pki_int/issue/spiffe-workload" {
  capabilities = ["create", "update"]
}

path "pki_int/cert/*" {
  capabilities = ["read"]
}
```

### `spiffe-admin` Policy

Administrative access to SPIFFE infrastructure:

- Full PKI management
- Secret management
- AppRole management
- Namespace administration

## Integration Examples

### Using Go SPIFFE Library

```go
import (
 "context"
 "github.com/spiffe/go-spiffe/v2/workloadapi"
)

ctx := context.Background()
client, err := workloadapi.New(ctx)
if err != nil {
 log.Fatal(err)
}
defer client.Close()

// Fetch SVID and trust bundle
svid, err := client.FetchX509SVID(ctx)
if err != nil {
 log.Fatal(err)
}

// Use certificate for mTLS
tlsCert := &tls.Certificate{
 Certificate: [][]byte{svid.Certificates[0].Raw},
 PrivateKey:  svid.PrivateKey,
}
```

### Using Python

```python
import requests
from requests.auth import HTTPBasicAuth
import json

# Authenticate with AppRole
response = requests.post(
    "http://localhost:8200/v1/auth/approle/login",
    headers={"X-Vault-Namespace": "spiffe"},
    json={"role_id": role_id, "secret_id": secret_id}
)
token = response.json()["auth"]["client_token"]

# Request certificate
cert_response = requests.post(
    "http://localhost:8200/v1/pki_int/issue/spiffe-workload",
    headers={
        "X-Vault-Namespace": "spiffe",
        "X-Vault-Token": token
    },
    json={"common_name": "my-workload.vault.spiffe"}
)

cert_data = cert_response.json()["data"]
```

## Advanced Configuration

### Custom Workload Identities

Add additional PKI roles for different workload types:

```hcl
resource "vault_pki_secret_backend_role" "api_servers" {
  namespace   = vault_namespace.spiffe.path
  backend     = vault_mount.pki_int.path
  name        = "api-servers"
  ttl         = "72h"
  max_ttl     = "720h"
  allow_any_name = true
  # ... additional configuration
}
```

### Custom Policies

Create role-specific policies:

```hcl
resource "vault_policy" "api_workload" {
  name = "api-workload"
  
  policy = <<EOT
path "secret/data/api/*" {
  capabilities = ["read"]
}

path "pki_int/issue/api-servers" {
  capabilities = ["create", "update"]
}
EOT
}
```

### Audit Logging

Enable audit logging for certificate issuance:

```bash
docker-compose exec vault vault audit enable file file_path=/vault/logs/audit.log
```

## Troubleshooting

### Certificate Issuance Fails

Check AppRole permissions:

```bash
docker-compose exec vault vault token lookup
```

Verify policy attachment:

```bash
docker-compose exec vault vault policy read spiffe-workload
```

### Certificate Verification Issues

Verify the complete certificate chain:

```bash
openssl verify -CAfile <(cat ca-cert.pem intermediate-cert.pem) workload-cert.pem
```

### Namespace Access Issues

Ensure AppRole is in correct namespace:

```bash
curl \
  -H "X-Vault-Namespace: spiffe" \
  http://localhost:8200/v1/auth/approle/role/spiffe-workload/role-id
```

## Security Considerations

- **Root CA**: Kept offline (backed up securely)
- **Intermediate CA**: Online, issues short-lived certificates
- **Workload Certificates**: 72-hour validity (short-lived)
- **Secret ID**: 24-hour validity, should be rotated
- **Namespace Isolation**: SPIFFE configuration in dedicated namespace

## Cleanup

To remove SPIFFE configuration:

```bash
cd docker
docker-compose run terraform terraform destroy -auto-approve
docker-compose down -v
```

## References

- [SPIFFE Project](https://spiffe.io/)
- [Vault PKI Secrets Engine](https://www.vaultproject.io/docs/secrets/pki)
- [Vault AppRole Auth Method](https://www.vaultproject.io/docs/auth/approle)
- [Vault Namespaces](https://www.vaultproject.io/docs/enterprise/namespaces)
