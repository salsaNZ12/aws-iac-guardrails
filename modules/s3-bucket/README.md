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

<!-- BEGIN_TF_DOCS -->

## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.9 |
| aws | ~> 6.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_s3_bucket.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_lifecycle_configuration.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_logging.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_logging) | resource |
| [aws_s3_bucket_ownership_controls.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_public_access_block.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_versioning.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| bucket\_name | Globally unique bucket name, 3 to 63 characters: lowercase letters, digits and hyphens. | `string` | n/a | yes |
| owner | Who is responsible for this bucket. Written to the Owner tag. | `string` | n/a | yes |
| force\_destroy | Allow deleting the bucket while it still has objects. Turn on only for throwaway environments. | `bool` | `false` | no |
| kms\_key\_arn | Customer-managed KMS key for encryption. Null uses S3-managed keys (AES-256). Encryption is always on. | `string` | `null` | no |
| logging\_target\_bucket | Bucket that receives access logs. Null turns access logging off. | `string` | `null` | no |
| tags | Extra tags. Owner and ManagedBy are always added. | `map(string)` | `{}` | no |
| versioning\_enabled | Keep old versions of objects. | `bool` | `true` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| arn | ARN of the bucket. |
| id | Name (ID) of the bucket. |

<!-- END_TF_DOCS -->
