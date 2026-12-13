# Module: s3-bucket

A private, encrypted S3 bucket.

## Safe defaults

- All four public access blocks are on. There is no input to turn them off.
- Objects are encrypted at rest: S3-managed keys by default, or your KMS key through `kms_key_arn`.
- Requests that do not use TLS are denied by a bucket policy.
- ACLs are disabled (`BucketOwnerEnforced`).
- Versioning is on by default. Incomplete multipart uploads are cleaned up after 7 days.
- `force_destroy` is off by default.
- Access logging is off unless `logging_target_bucket` is given. Checkov may report this in stage 4.

## Example

```hcl
module "artifacts" {
  source = "../../modules/s3-bucket"

  bucket_name = "demo-artifacts-123456789012"
  owner       = "platform-team"
}
```

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `bucket_name` | string | required | Globally unique, 3 to 63 characters |
| `owner` | string | required | Written to the `Owner` tag |
| `versioning_enabled` | bool | `true` | Keep old object versions |
| `kms_key_arn` | string | `null` | Customer KMS key (null = S3-managed keys) |
| `logging_target_bucket` | string | `null` | Where access logs go (null = off) |
| `force_destroy` | bool | `false` | Delete the bucket even if it has objects |
| `tags` | map(string) | `{}` | Extra tags |

## Outputs

| Name | Description |
|---|---|
| `id` | Bucket name |
| `arn` | Bucket ARN |
