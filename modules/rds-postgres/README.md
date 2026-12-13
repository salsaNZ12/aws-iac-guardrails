# Module: rds-postgres

A PostgreSQL database on RDS in private subnets.

## Safe defaults

- Storage is always encrypted. There is no input to turn it off.
- Never publicly accessible. There is no input to change that.
- The administrator password is generated and stored by RDS in AWS Secrets Manager
  (`manage_master_user_password`). No password is ever written in code, a variable or a plan.
- Automated backups are always on (7 days by default). Final snapshot and deletion protection are on
  by default, so a throwaway environment must opt out explicitly:
  `deletion_protection = false` and `skip_final_snapshot = true`.
- IAM database authentication, minor version upgrades and CloudWatch log export are enabled.
- Not included yet: enhanced monitoring, Performance Insights and a custom parameter group.
  Checkov may report some of them in stage 4.

## Example

```hcl
module "database" {
  source = "../../modules/rds-postgres"

  name                   = "demo-db"
  owner                  = "platform-team"
  subnet_ids             = module.network.private_subnet_ids
  vpc_security_group_ids = [module.db_sg.id]

  # Throwaway environment only:
  deletion_protection = false
  skip_final_snapshot = true
}
```

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | string | required | Instance identifier |
| `owner` | string | required | Written to the `Owner` tag |
| `subnet_ids` | list(string) | required | Private subnets, at least two zones |
| `vpc_security_group_ids` | list(string) | required | Who may connect |
| `engine_version` | string | `16` | PostgreSQL version |
| `instance_class` | string | `db.t4g.micro` | Instance size |
| `allocated_storage` | number | `20` | GiB |
| `db_name` | string | `app` | First database |
| `master_username` | string | `dbadmin` | Administrator user |
| `kms_key_arn` | string | `null` | Customer KMS key (null = AWS-managed key) |
| `multi_az` | bool | `false` | Standby in a second zone |
| `backup_retention_period` | number | `7` | Days, 1 to 35 |
| `deletion_protection` | bool | `true` | Refuse deletion |
| `skip_final_snapshot` | bool | `false` | Skip the snapshot on delete |
| `apply_immediately` | bool | `false` | Apply now, not in the maintenance window |
| `tags` | map(string) | `{}` | Extra tags |

## Outputs

| Name | Description |
|---|---|
| `address` | Host name |
| `port` | Port |
| `db_name` | First database name |
| `master_user_secret_arn` | Secret that holds the administrator password |
