# Artifactory trusts Vault's identity tokens

**Proved live on the JFrog Cloud trial (darkedges.jfrog.io, 2026-12-19):** a GitHub Actions job gets a Vault identity token and trades it for a
short-lived Artifactory access token scoped to one group, with no stored secret. See `examples/github-actions-artifactory.yml`. JFrog documents
OIDC integration as an Enterprise X / Enterprise+ feature; the trial included it.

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

- Artifactory must reach `https://<vault_url>/v1/identity/oidc/.well-known/openid-configuration` and the keys over HTTPS, and trust the certificate.
  `vault_url` is the **public** issuer host, not the internal one (see "Choose the issuer once" below).
- `JFROG_ACCESS_TOKEN` (an admin token) in the environment; never in a file. Set `artifactory_url` and `vault_url` in `artifactory.auto.tfvars` (git-ignored).
- State in S3: copy `backend_override.tf.example` to `backend_override.tf` (git-ignored) and fill it in.
- `terraform init` downloads the `jfrog/platform` provider.

## Choose the issuer once

JFrog Cloud fetches the issuer's discovery document the first time it is asked, and **remembers that issuer URL**. When the document was still
naming an internal host, JFrog fetched it once, could not reach the key address inside, and never asked again for that URL: every exchange failed
after 31 seconds with `Failed to get public key`, with no request reaching the issuer, through a provider recreation, a provider-type change and
about seven hours. A new issuer URL worked at once.

So publish the discovery document in its final form (issuer and `jwks_uri` on the public host, via `oidc_issuer_url` in the Vault module) before
pointing an external verifier at it, and if the issuer has to change later, expect to need a new hostname. To see whether a verifier reached you at
all, look at your ingress log for its requests to the two `.well-known` paths; a made-up unsigned token sent to
`<jfrog>/access/api/v1/oidc/token` (that endpoint needs no credential) is a quick probe: a verifier that cannot get the key answers after a long
wait, a working one answers `Invalid signature` immediately.

## Two workloads, two repositories (the isolation demo)

An identity's `artifactory.group` decides what its access token can reach. To show that one workload cannot use its identity on another's
repository, `repository_access` makes one group per repository, each with `READ` on that repository only:

```hcl
# artifactory.auto.tfvars
repository_access = {
  "docker-readers" = "docker-trial"
  "tf-readers"     = "tf-trial"
}
```

and each identity points at its own group: `identities/github_mtls-test.yaml` (`docker-readers`) and
`identities/github_artifactory-demo-terraform.yaml` (`tf-readers`). The repositories must already exist (this provider cannot create them).

`examples/github-actions-artifactory-isolation.yml` is run in each repository. It prints the decoded SPIFFE token and the decoded Artifactory
token, reads its own repository (expects `200`) and the other one (expects `403`), tries to sign in to Vault as the other workload's identity
(expects a refusal), and fails the job if any of it differs, so a green run means the isolation held. The token it prints has the SPIFFE ID in
`azp` and Vault's entity id in `sub`: a SPIFFE-formatted OIDC token, not a strict JWT-SVID (whose `sub` is the SPIFFE ID); the run shows both.

The `readers` group that was made by hand keeps its access to both repositories but no identity maps to it any more.

## Using it from a workflow

`examples/github-actions-artifactory.yml` is the proved flow. The exchange request names the provider and its type:

```json
{ "grant_type": "urn:ietf:params:oauth:grant-type:token-exchange",
  "subject_token_type": "urn:ietf:params:oauth:token-type:id_token",
  "subject_token": "<the Vault identity token>",
  "provider_name": "vault-spiffe",
  "provider_type": "Generic OpenID Connect" }
```

The access token it returns is used as a bearer token against Artifactory (`/artifactory/api/repositories`, `/artifactory/<repo>/<path>` and so on),
limited to the group in the identity's `artifactory:` block.
