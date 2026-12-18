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

An application identity opts in:

```yaml
authentication:
  github_repo: "owner/name"
  github_ref: "refs/heads/main"          # optional
  github_environment: "production"       # optional; when set it replaces the ref
```

Vault then trusts a GitHub OIDC token only if its audience is `github_actions_audience`, its repository is exactly `github_repo`, and its
ref (or environment) matches. The workflow gets a 10-minute Vault token for that identity's entity, then reads
`identity/oidc/token/application_identity` or issues `pki_intermediate/issue/spiffe-svid`. See `examples/github-actions-svid.yml`.
No secret is stored in GitHub. Vault must be able to reach GitHub's OIDC discovery URL.

## The AI Gateway

The `aigateway` identity and `aigateway-broker` policy give the gateway what it needs from Vault (Transit signing for `aigw-*` keys,
read of `secret/data/aigw/*`). See darkedges/aigateway issue 65.
