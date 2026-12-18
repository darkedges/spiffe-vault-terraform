# SPIFFE alignment and GitHub Actions

What follows the SPIFFE specifications, what does not, and how a GitHub Actions workflow gets a SPIFFE token.

## Follows the specifications

| Spec | How |
|---|---|
| SPIFFE-ID, trust domain | One `trust_domain` variable, validated (`a-z 0-9 . - _`, at most 255). Every ID, URI SAN and audience is built from it. |
| SPIFFE-ID, path | Each segment is letters, digits, `.`, `-`, `_`, never empty, `.` or `..`. An entity whose segments break this fails at plan time. A human's name becomes a slug (`Nicholas Irving` is `nicholas-irving`), or set `identity.spiffe_name`. |
| X509-SVID | Role `spiffe-svid`: leaf certificate, one URI SAN, `digitalSignature` only, server and client auth, EC P-256, short life, not stored. The URI SAN must equal the caller's own `spiffe_id` (Vault identity templating), so nobody can get an SVID for another identity. |

## Does not follow, and why

- **JWT-SVID.** Vault identity tokens reserve `sub` (it is the entity id), so the SPIFFE ID is in `azp`. A consumer maps `azp`. Use the X.509-SVID where the exact spec form matters.
- **Revocation.** SVIDs are not revoked; they expire (default 1 hour, at most 24).
- **Trust bundle distribution.** The SPIFFE Workload API and federation are not provided. Verifiers fetch the CA chain from Vault.

## GitHub Actions

A repository gets its own identity, `identities/github_<name>.yaml`, with the SPIFFE ID
`spiffe://<trust domain>/github/<owner>/<repo>`:

```yaml
identity:
  name: "mtls-test"
  owner: "DarkEdgesAU"
  repo: "hashicorp-vault-mtls-spiffe-go-app"
authentication:
  ref: "refs/heads/main"          # optional
  environment: "production"       # optional; when set it replaces the ref
```

Vault trusts a GitHub OIDC token only if its audience is `github_actions_audience`, its repository is exactly `owner/repo`, and its
ref (or environment) matches. The workflow gets a 10-minute Vault token for that identity's entity, then:

- gets a JWT from `identity/oidc/token/github_identity` (`azp` is the SPIFFE ID, audience `github_token_audience`), and
- has Vault sign an X.509-SVID for a key it made itself (`pki_intermediate/sign/spiffe-svid`). Vault checks the CSR's URI SAN against the
  identity's own SPIFFE ID. Another identity's ID, a non-SPIFFE URI and DNS names are all refused.

See `examples/github-actions-svid.yml`. No secret is stored in GitHub. Vault must reach GitHub's OIDC discovery URL, and the
runner must reach Vault: an internal Vault needs a self-hosted runner.

**A verifier must still check** that the certificate carries exactly one URI SAN. Vault cannot require that, and it will sign a CSR with
no SAN at all. Where the JWT is also sent, `azp` must equal the certificate's URI SAN.

**Chains:** the two intermediates share a key, so the default issuer is set explicitly. Use the `ca_chain` in the signing response
and the root from `pki_root/ca/pem` as the trust anchor.

## The AI Gateway

The `aigateway` identity and `aigateway-broker` policy give the gateway what it needs from Vault (Transit signing for `aigw-*` keys,
read of `secret/data/aigw/*`). See darkedges/aigateway issue 65.
