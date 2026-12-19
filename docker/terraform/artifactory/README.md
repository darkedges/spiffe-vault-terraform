# Artifactory trusts Vault's identity tokens

Prepared for the JFrog trial, **not yet applied**. See the backlog issue for the licence requirement: OIDC integration needs Enterprise X or
Enterprise+.

What it creates in Artifactory: one OIDC provider (generic, issuer `<vault>/v1/identity/oidc`, audience `token_audience`) and, for every
GitHub identity that has an `artifactory:` block in its yaml, an identity mapping that matches the token's `azp` to the identity's SPIFFE ID and
returns an access token scoped to one existing group.

In the Vault module, `github_artifactory` is the token role and `github-artifactory-token` the policy. An identity opts in with two things
in `identities/github_<name>.yaml`:

```yaml
policies:
  identity_policies:
    - github-artifactory-token
artifactory:
  group: "ci-readers"   # must already exist in Artifactory, with only what the workflow needs
```

## Before you apply

- Artifactory must reach `https://<vault>/v1/identity/oidc/.well-known/openid-configuration` and the keys over HTTPS, and trust the certificate.
- `JFROG_ACCESS_TOKEN` (an admin token) in the environment; never in a file. Set `artifactory_url` in `artifactory.auto.tfvars` (git-ignored).
- State in S3: copy `backend_override.tf.example` to `backend_override.tf` (git-ignored) and fill it in.
- `terraform init` downloads the `jfrog/platform` provider.

## What to check first on the trial

1. Does a mapping on `azp` match? (The docs do not say a non-standard claim is supported.) The unit to prove is the first exchange.
2. Does the exchange need a JFrog credential? The two reference pages disagree.
3. Is `provider_type` spelled `generic` or `Generic`? The REST page and the Terraform page differ in case for GitHub.
4. What the audit log records for a token issued this way.

## The GitHub control (diagnostic)

If the exchange with Vault's token fails and the cause is unclear, `github_control` adds a second provider that trusts GitHub's own tokens for
one repository, through JFrog's built-in GitHub provider type. Add to `artifactory.auto.tfvars`:

```hcl
github_control = {
  organization = "DarkEdgesAU"
  repository   = "DarkEdgesAU/hashicorp-vault-mtls-spiffe-go-app"
  group        = "readers"
}
```

Then run the `artifactory-github-control` workflow in that repository. If it works, the platform and licence are fine and the problem is
how JFrog reads Vault's issuer; if it fails the same way, it is the trial or the platform. Remove the variable afterwards.
