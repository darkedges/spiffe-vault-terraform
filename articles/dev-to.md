---
title: "Workload identity with no stored secrets: GitHub Actions to Vault to SPIFFE to Artifactory"
published: false
description: "A GitHub Actions job gets a SPIFFE certificate (PEM) and a SPIFFE-formatted JWT from HashiCorp Vault, then trades the JWT for an Artifactory token. Real requests and responses, and the gotchas."
tags: security, devops, githubactions, tutorial
canonical_url:
cover_image:
---

Most CI pipelines authenticate to other systems with a secret someone pasted into a settings page: an Artifactory API key, a cloud
access key, a password. It leaks, it gets copied to the wrong repository, and nobody rotates it.

This post builds the alternative, end to end: **a GitHub Actions job proves who it is with its own short-lived GitHub token, and from that
alone gets a SPIFFE X.509 certificate (PEM files), a SPIFFE-formatted JWT, and an Artifactory access token.** No secret is stored in GitHub.
The Vault requests and responses below (the JWT, the certificates, the refusals) were captured from a throwaway Vault running this Terraform, with the
names changed to `example.org` and private keys and tokens blanked. The GitHub login and the Artifactory exchange are abridged from real runs, and say so where they are.

The Terraform is open source: **[github.com/darkedges/spiffe-vault-terraform](https://github.com/darkedges/spiffe-vault-terraform)**.

```text
GitHub job ──(1) GitHub OIDC token──────────────────▶ Vault  (JWT auth, bound to ONE repo + branch)
                                                         │
            ◀─(2) Vault token for that repo's identity──┘
                 │
                 ├─(3) X.509 SVID  ──▶ PEM certificate with spiffe://… as the URI SAN  ──▶ mTLS to a service
                 ├─(4) SPIFFE JWT  ──▶ Vault identity token, azp = the SPIFFE ID
                 └─(5) trade the JWT at Artifactory ──▶ short-lived access token for ONE group
```

## Why build it this way: Vault's SPIFFE engine is an Enterprise add-on

HashiCorp Vault has a **SPIFFE secrets engine** that mints SPIFFE JWTs (JWT-SVIDs) properly. It is documented as part of **Vault Enterprise**, so it is not in the community
edition that most of us run (the official `hashicorp/vault` image). I wanted SPIFFE identities on community Vault, so this setup is deliberately assembled from the parts that
*are* in the community edition:

| You need | The community-edition part used |
|---|---|
| A certificate carrying a SPIFFE ID (X.509-SVID) | the **PKI** secrets engine: a role that only allows the one URI SAN belonging to the caller, taken from its identity |
| A JWT carrying a SPIFFE ID | the **identity (OIDC) tokens** engine: a role template puts the SPIFFE ID in a claim |
| Proof of who the caller is, with no stored secret | **JWT auth** for GitHub Actions (and AppRole or Kubernetes auth for other workloads) bound to one repository and branch |
| A name per workload | one **entity** per identity, with the SPIFFE ID as metadata, written by Terraform from a yaml file |

The trade-off is real and I come back to it in the gotchas: Vault's identity tokens always keep `sub` for their own entity id, so the SPIFFE ID travels in the `azp`
claim instead of `sub`. If you have Vault Enterprise, use its SPIFFE engine and get proper JWT-SVIDs. If you don't, this gets you a certificate that is a genuine X.509-SVID and a
SPIFFE-formatted JWT that every verifier I use (Artifactory, my own services) accepts.

## What is a SPIFFE ID here?

A name for a workload, like `spiffe://example.org/github/example-org/payments`. It is put in two places: the **URI SAN of an X.509
certificate** (an X.509-SVID) and a **claim in a JWT**. Services check the name, not an IP address or a shared password.

## Setup: one yaml file per identity

An identity is a small file in `docker/terraform/identities/`. This one says: the workflows of `example-org/payments`, on `main`, may get SPIFFE
tokens, and may trade them for the Artifactory group `team-a-readers`:

```yaml
identity:
  name: "payments"
  owner: "example-org"
  repo: "payments"
authentication:
  ref: "refs/heads/main"
policies:
  identity_policies:
    - github-artifactory-token
artifactory:
  group: "team-a-readers"
```

`terraform apply` turns that into a Vault JWT login role that accepts **exactly** that repository and branch, an entity with the SPIFFE ID as
metadata, and an Artifactory identity mapping. A workflow from any other repository is refused at the door.

## Step 1: the job signs in to Vault with its GitHub token

GitHub gives the job a short-lived OIDC token. The job asks Vault to log it in:

```bash
# the audience must match what Vault expects, so a token minted for another service is useless here
curl -sSf -H "Authorization: Bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
  "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=https://vault.example.org"        # -> {"value":"<GitHub JWT>"}

curl -sSf -X POST https://vault.example.org/v1/auth/github-actions/login \
  -d '{"role":"payments","jwt":"<GitHub JWT>"}'
```

```json
{ "auth": { "client_token": "<redacted>", "policies": ["default"], "lease_duration": 600, "...": "..." } }
```

Ten minutes, and only a stepping stone to the next requests.

## Step 2: the SPIFFE JWT

```bash
curl -s -H "X-Vault-Token: $VAULT_TOKEN" https://vault.example.org/v1/identity/oidc/token/application_identity
```

```json
{
  "data": {
    "client_id": "spiffe://example.org/gateway",
    "token": "eyJhbGciOiJSUzI1NiIsImtpZCI6ImNkNzNkZmRjLTYzNWItNzg2YS1mNzJlLTA2ZTAwNmM4NGM3ZCJ9.eyJhcHBpbmZvIjp7ImJ1c2luZXNzX3VuaXQiOiJlbmdpbmVlcmluZyIsImVudmlyb25tZW50IjoicHJvZHVjdGlvbiJ9LCJhdWQiOiJzcGlmZmU6Ly9kYXJrZWRnZXMuYXUvZ2F0ZXdheSIsImF6cCI6InNwaWZmZTovL2RhcmtlZGdlcy5hdS9hcHBsaWNhdGlvbi9wcm9kdWN0aW9uL2VuZ2luZWVyaW5nL2FpZ2F0ZXdheSIsImV4cCI6MTc5Nzc1NTM1NiwiZ3JvdXBzIjpudWxsLCJpYXQiOjE3OTc2Njg5NTYsImlzcyI6Imh0dHBzOi8vdmF1bHQuZXhhbXBsZS5vcmcvdjEvaWRlbnRpdHkvb2lkYyIsIm5hbWVzcGFjZSI6InJvb3QiLCJuYmYiOjE3OTc2Njg5NTYsInN1YiI6Ijk5YjkwNDNhLTQ1NjUtYTQ0Mi1lODEzLTZiNDY1NTA2YjgxZSJ9.<signature>",
    "ttl": 86400
  },
  "mount_type": "identity"
}
```

Decoded (header, then payload):

```json
{
  "alg": "RS256",
  "kid": "cd73dfdc-635b-786a-f72e-06e006c84c7d"
}
```

```json
{
  "appinfo": {
    "business_unit": "engineering",
    "environment": "production"
  },
  "aud": "spiffe://example.org/gateway",
  "azp": "spiffe://example.org/application/production/engineering/aigateway",
  "exp": 1797755356,
  "groups": null,
  "iat": 1797668956,
  "iss": "https://vault.example.org/v1/identity/oidc",
  "namespace": "root",
  "nbf": 1797668956,
  "sub": "99b9043a-4565-a442-e813-6b465506b81e"
}
```

The SPIFFE ID is in **`azp`**. Anyone can check the signature without a Vault token, because the keys are public:

```bash
curl -s https://vault.example.org/v1/identity/oidc/.well-known/openid-configuration
```

```json
{
  "issuer": "https://vault.example.org/v1/identity/oidc",
  "jwks_uri": "https://vault.example.org/v1/identity/oidc/.well-known/keys",
  "response_types_supported": [
    "id_token"
  ],
  "subject_types_supported": [
    "public"
  ],
  "id_token_signing_alg_values_supported": [
    "RS256",
    "RS384",
    "RS512",
    "ES256",
    "ES384",
    "ES512",
    "EdDSA"
  ]
}
```

```bash
curl -s https://vault.example.org/v1/identity/oidc/.well-known/keys     # (one key shown, abridged)
```

```json
{
  "keys": [
    {
      "use": "sig",
      "kty": "RSA",
      "kid": "2dbbf349-57d9-bfa3-94a3-06656ccf8e5f",
      "alg": "RS256",
      "n": "vXfTi8BbGuKQCGb0gbvDZXaE...",
      "e": "AQAB"
    }
  ]
}
```

## Step 3: the X.509-SVID, as PEM files

Two ways to get a certificate. Either the workload makes its own key and sends a signing request (the private key never leaves the runner):

```bash
openssl ecparam -name prime256v1 -genkey -noout -out key.pem
openssl req -new -key key.pem -subj "/" -addext "subjectAltName=URI:spiffe://example.org/application/production/engineering/aigateway" -out c.csr

curl -s -H "X-Vault-Token: $VAULT_TOKEN" -X POST https://vault.example.org/v1/pki_intermediate/sign/spiffe-svid \
  -d "$(jq -n --rawfile csr c.csr '{csr:$csr, ttl:"15m"}')"
```

```json
{
  "data": {
    "certificate": "-----BEGIN CERTIFICATE-----\n...",
    "issuing_ca": "-----BEGIN CERTIFICATE-----\n...",
    "ca_chain": [
      "-----BEGIN CERTIFICATE-----\n..."
    ],
    "expiration": 1797669858
  }
}
```

...or Vault makes the key pair (`issue` instead of `sign`), which is simpler for a short-lived job:

```bash
curl -s -H "X-Vault-Token: $VAULT_TOKEN" -X POST https://vault.example.org/v1/pki_intermediate/issue/spiffe-svid -d '{"ttl":"15m"}'
```

```json
{
  "data": {
    "certificate": "-----BEGIN CERTIFICATE-----\n...",
    "private_key": "-----BEGIN EC PRIVATE KEY-----\n<redacted>",
    "private_key_type": "ec",
    "ca_chain": [
      "..."
    ],
    "expiration": 1797669859
  },
  "errors": null
}
```

The `certificate` is a PEM file you can write straight to disk. This is the actual certificate from the `sign` response above (the CA is a throwaway):

```text
-----BEGIN CERTIFICATE-----
MIIDdjCCAl6gAwIBAgIUDk/+VmY/+zQ7h+5vxCbcnbR1rFUwDQYJKoZIhvcNAQEL
BQAwWjESMBAGA1UEChMJRGFya0VkZ2VzMRswGQYDVQQLExJBSSBFbmdpbmVlcmlu
ZyBBTloxJzAlBgNVBAMTHkludGVybWVkaWF0ZSBDQSBmb3IgcHJvZHVjdGlvbjAe
Fw0yNjEyMTkwODI4NDhaFw0yNjEyMTkwODQ0MThaMAAwWTATBgcqhkjOPQIBBggq
hkjOPQMBBwNCAAS9OtV+hVeWFGHwxps4eFqLOVwq6B0Iz9nUB4DqKWOMWr0/uGeu
YUCyyJ2xUkoxWzrWZOYwBvqteeMGY4w8DmXNo4IBVzCCAVMwDgYDVR0PAQH/BAQD
AgeAMB0GA1UdJQQWMBQGCCsGAQUFBwMBBggrBgEFBQcDAjAdBgNVHQ4EFgQUyo8G
XSvdackHmZ/0ddBm/edNG20wHwYDVR0jBBgwFoAUjMyhAUK40O0OlkhNsr870Mn8
dj4wTAYIKwYBBQUHAQEEQDA+MDwGCCsGAQUFBzAChjBodHRwczovL3ZhdWx0LmV4
YW1wbGUub3JnL3YxL3BraV9pbnRlcm1lZGlhdGUvY2EwUAYDVR0RAQH/BEYwRIZC
c3BpZmZlOi8vZGFya2VkZ2VzLmF1L2FwcGxpY2F0aW9uL3Byb2R1Y3Rpb24vZW5n
aW5lZXJpbmcvYWlnYXRld2F5MEIGA1UdHwQ7MDkwN6A1oDOGMWh0dHBzOi8vdmF1
bHQuZXhhbXBsZS5vcmcvdjEvcGtpX2ludGVybWVkaWF0ZS9jcmwwDQYJKoZIhvcN
AQELBQADggEBAKo6D+W4xM+g/0JLyzZ7j2nxAy9xGMxGfapwu7ypNrx/CTaLzWsG
NdacEkvOKX1WUVnyoCsRFtTmaX/cGPgqRCnUsqZ/e2XkeGVzQpYOPGm0Nu9v2wOs
743bAIiHuR+2zv0FlU1GbAXlY91PaB+WNA3D22QyUKGhKCvRoN27zz094Yjrqs3u
J6mvJThnWDVuvWCopBY80JyFv0vKP/hzEMvoMwfTMrF5mqZ5d9OcYqeGTps4JudI
UFkhFq6XZRhzGxLXpNzJe04ZQq8SZ9ZoaADHQuEEempJGD68N5wWTA0n7+usgYDE
bq2oTwF95YShVFbhJAcdU31fJeVX19nZbpQ=
-----END CERTIFICATE-----
```

What is in it:

```text
Signature Algorithm: sha256WithRSAEncryption
Issuer: O=DarkEdges, OU=AI Engineering ANZ, CN=Intermediate CA for production
Not Before: Dec 19 08:28:48 2026 GMT
Not After : Dec 19 08:44:18 2026 GMT
Subject: 
Public Key Algorithm: id-ecPublicKey
X509v3 Key Usage: critical
Digital Signature
X509v3 Extended Key Usage: 
TLS Web Server Authentication, TLS Web Client Authentication
CA:8F:06:5D:2B:DD:69:C9:07:99:9F:F4:75:D0:66:FD:E7:4D:1B:6D
CA Issuers - URI:https://vault.example.org/v1/pki_intermediate/ca
X509v3 Subject Alternative Name: critical
URI:spiffe://example.org/application/production/engineering/aigateway
URI:https://vault.example.org/v1/pki_intermediate/crl
```

One URI SAN, `spiffe://…`; no CN, not a CA, and a 15-minute life. It verifies against the root (`openssl verify -CAfile root.pem -untrusted chain.pem svid.pem` prints `svid.pem: OK`).

### The server side

A server needs a certificate too, and its identity is also a SPIFFE ID plus the DNS names it is called by. A separate Vault role (`spiffe-server`) can only
issue for the names listed in Terraform, nothing else:

```text
Subject: CN=vault-mtls-server.sandbox.svc
Subject Alternative Name: DNS:vault-mtls-server, DNS:vault-mtls-server.sandbox, DNS:vault-mtls-server.sandbox.svc,
                          URI:spiffe://example.org/ns/sandbox/sa/webapp-sa
```

### What must be refused

Asking for someone else's SPIFFE ID, a non-SPIFFE URI, a DNS name, or a server certificate for another host are all refused by Vault. Two examples, the first from the
client role and the second from the server role:

```json
{"errors":["URI Subject Alternative Names were provided via CSR which are not valid for this role"]}
```

```json
{"errors":["common name evil.example.org not allowed by this role"]}
```

## Step 4: trade the JWT for an Artifactory token

In a GitHub job the identity token for Artifactory has its own audience (the service it is for) and a five-minute life, so one service's token is useless at another:

```json
{ "aud": "https://artifactory.example.com", "azp": "spiffe://example.org/github/example-org/payments",
  "iss": "https://vault-oidc.example.org/v1/identity/oidc", "github": { "owner": "example-org", "repository": "payments" },
  "sub": "<vault entity id>", "exp": "<now + 5 minutes>" }
```

```bash
curl -sS -X POST https://example.jfrog.io/access/api/v1/oidc/token -H "Content-Type: application/json" -d '{
  "grant_type": "urn:ietf:params:oauth:grant-type:token-exchange",
  "subject_token_type": "urn:ietf:params:oauth:token-type:id_token",
  "subject_token": "<the Vault JWT>",
  "provider_name": "vault-spiffe",
  "provider_type": "Generic OpenID Connect" }'
```

No Artifactory credential is needed for this call. Artifactory fetches Vault's public keys, checks the signature, matches `azp` against its identity mappings, and returns
an access token (abridged, token redacted). Decoded, it says what the identity can do:

```json
{ "iss": "jfac@…", "sub": "vault-spiffe/spiffe-payments", "scp": "applied-permissions/groups:\"team-a-readers\"", "aud": "*@*", "iat": "…", "exp": "iat + 15 minutes" }
```

## Does one workload stay out of the other's repository?

Two repositories, two identities, two groups with `READ` on one Artifactory repository each. Each job reads its own and then the other's:

```text
REQUEST  GET /artifactory/api/storage/repo-a   (own repository)
TOKEN    SPIFFE azp=spiffe://example.org/github/example-org/payments -> Artifactory scp=applied-permissions/groups:"team-a-readers"
RESPONSE HTTP 200 (expected 200): as it should be

REQUEST  GET /artifactory/api/storage/repo-b   (the other workload's repository)
RESPONSE HTTP 403 (expected 403): as it should be
Repositories this token can see: repo-a

REQUEST  Vault login as the OTHER identity 'orders' with this repository's GitHub token
RESPONSE HTTP 400: refused (error validating claims: claim "repository" does not match any associated bound claim values)
ISOLATION HELD: own repository readable, the other refused, the other identity unreachable.
```

The job fails if any line is not as expected, so a green run means the isolation held. Both repositories pass the same check in the other direction.

## Three gotchas that cost me hours

### 1. It is a SPIFFE-formatted JWT, not a strict JWT-SVID

A real JWT-SVID has the SPIFFE ID in **`sub`**. Vault's identity tokens always put the entity id in `sub`; a role template that sets it is refused
(`top level key "sub" not allowed`), which I confirmed on a Vault 2.2.2 instance. That is exactly the gap the Enterprise SPIFFE engine fills (see
the section above), and the reason this setup carries the ID in `azp`. Verifiers that read `azp` (Artifactory, your own services) are unaffected; a verifier that insists
on `sub` is not served. Say so up front instead of calling it a JWT-SVID.

### 2. JFrog Cloud remembers an issuer URL

I first pointed the Artifactory provider at an issuer whose discovery document still named an internal host. Artifactory fetched it once, could not reach the
key address inside, and **never asked again**. Every exchange failed after 31 seconds with `Failed to get public key`, with no request reaching
my server, through a provider recreation, a changed provider type and hours of waiting. A new issuer URL worked immediately. Make the discovery document
final and public before an external verifier sees it, and if it ever changes, plan for a new hostname.

### 3. Your CDN may refuse the verifier

Cloudflare's Browser Integrity Check answered `403` (error 1010) to some library user agents on the host that serves the keys. Turn it off for that host
only, and let it serve nothing but the two discovery paths.

## Try it

- Terraform and examples: [github.com/darkedges/spiffe-vault-terraform](https://github.com/darkedges/spiffe-vault-terraform) (the workflow is `examples/github-actions-artifactory-isolation.yml`).
- You need Vault with PKI and JWT auth (community is enough for everything here), and an Artifactory with OIDC integration (documented as an
  Enterprise X feature; the Cloud trial included it).

The point is the shape: **identity is the credential**. The job holds nothing worth stealing, and every token is short-lived, scoped to one service,
and only issued to the one repository and branch it was meant for.
