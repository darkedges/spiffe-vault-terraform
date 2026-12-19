Your CI pipeline probably still has an API key pasted into a settings page. What if the job held nothing worth stealing?

I built a setup where a GitHub Actions job proves who it is with its own short-lived token, and from that alone gets:

- a SPIFFE X.509 certificate (PEM) for mTLS
- a SPIFFE-formatted JWT
- a short-lived Artifactory access token, scoped to one group

No secret is stored in GitHub. Each identity is one yaml file in Terraform, bound to one repository and one branch.

Why custom? Vault's SPIFFE secrets engine is an Enterprise add-on. This one runs on community Vault, assembled from PKI, identity tokens and JWT auth.

I tested it properly: two workloads, two Artifactory repositories. Each can read its own, gets a 403 on the other, and cannot even sign in to Vault as the other identity. The job fails if any of that is not true.

Three things that cost me hours:

- Vault will not let a template set the JWT `sub`, so the SPIFFE ID travels in `azp`. Close, but not a strict JWT-SVID.
- JFrog Cloud remembers an issuer URL. It fetched my discovery document once while it named an internal host, and never asked again until I used a new hostname.
- A CDN bot check refused the verifier's user agent on the key host.

Terraform and the example workflow: https://github.com/darkedges/spiffe-vault-terraform
Deep dive with every request and response: [dev.to article link]

#SPIFFE #HashiCorpVault #DevSecOps #GitHubActions #WorkloadIdentity
