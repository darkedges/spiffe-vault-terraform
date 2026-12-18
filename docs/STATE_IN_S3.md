# Terraform state in S3

For applying this configuration to a real Vault. The dev container keeps local state and needs none of this.

## Why a separate credential

The state of this configuration describes the Vault itself. If the AWS credentials to reach that state were issued by the same Vault
(its AWS secrets engine), a Vault that is down or misconfigured would lock you out of the state you need to repair it. Use a credential
that does not depend on this Vault: an AWS SSO profile, or an IAM user or role of your own.

State can hold sensitive values, so the bucket should be private, versioned and encrypted; the backend sets `encrypt = true`.

## Steps

1. Give the identity you will use the policy in `aws-state-policy.json` (replace the bucket name). It covers only the
   `spiffe-vault-terraform/` prefix: the state object and its lock object, and listing that prefix. If another project already shares
   the bucket, add this as a second statement set, do not widen the existing prefix.
2. Back up the local state, which is the only copy until the migration succeeds:
   `cp terraform.tfstate terraform.tfstate.pre-s3` (both match `*.tfstate*`, so Git ignores them).
3. Sign in to AWS with that identity (`aws sso login --profile <name>`, then `$env:AWS_PROFILE = "<name>"`).
4. In `docker/terraform`: `cp backend_override.tf.example backend_override.tf` and fill in the bucket and its region.
5. `terraform init -migrate-state` and answer `yes` to copy the existing state.
6. `terraform plan "-var-file=internal.tfvars"` must report **no changes**. If it reports any, stop: the migration did not carry the state.
7. Keep `terraform.tfstate.pre-s3` until a later `plan` and `apply` have gone through S3, then remove it.

## Locking

`use_lockfile = true` makes Terraform write a `.tflock` object next to the state and fail a second run while it exists. It needs
Terraform 1.10 or later and no DynamoDB table. If a run is killed and leaves the lock behind: `terraform force-unlock <id>`.
