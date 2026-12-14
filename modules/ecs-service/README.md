# Module: ecs-service

A Fargate service with its own cluster, log group and execution role.

## Safe defaults

- The image tag `latest` is rejected, and so is an image with no tag at all (Docker pulls that as
  `latest`). Use a specific tag such as `:1.0.0`, or a digest (`@sha256:...`), so a deployment can be
  repeated.
- The container's root filesystem is read-only. Turn it off only if the image must write to it.
- Tasks get no public IP unless `assign_public_ip = true`.
- The task has no AWS permissions. The execution role can read only the secrets that were passed in,
  and nothing else beyond the standard ECS execution policy.
- Secrets go in `secrets` (an ARN per variable), never in `environment`.
- Failed deployments roll back automatically (deployment circuit breaker).
- Logs are kept 30 days by default.

## Things to know

- With no NAT gateway or VPC endpoints (the `network` module has neither), tasks in public subnets need
  `assign_public_ip = true` to pull their image. Keep their security group open only to the load
  balancer.
- Container Insights is off by default because it adds CloudWatch cost. Checkov may report it in
  stage 4.
- `cpu` and `memory` must be a valid Fargate pair. Terraform cannot check that without the AWS API,
  so an invalid pair fails at `plan` or `apply`, not at `validate`.

## Example

```hcl
module "api" {
  source = "../../modules/ecs-service"

  name               = "demo-api"
  owner              = "platform-team"
  image              = "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/api:1.0.0"
  container_port     = 8000
  subnet_ids         = module.network.public_subnet_ids
  security_group_ids = [module.api_sg.id]
  assign_public_ip   = true
}
```

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | string | required | Cluster, task and service name |
| `owner` | string | required | Written to the `Owner` tag |
| `image` | string | required | Image with a specific tag (not `latest`) or a digest |
| `container_port` | number | required | Port the container listens on |
| `subnet_ids` | list(string) | required | Subnets for the tasks |
| `security_group_ids` | list(string) | required | Security groups for the tasks |
| `assign_public_ip` | bool | `false` | Public IP for each task |
| `target_group_arn` | string | `null` | Load balancer target group |
| `health_check_grace_period_seconds` | number | `60` | Used only with a target group |
| `desired_count` | number | `1` | Number of tasks |
| `cpu` | number | `256` | Task CPU units |
| `memory` | number | `512` | Task memory, MiB |
| `cpu_architecture` | string | `X86_64` | `X86_64` or `ARM64` |
| `read_only_root_filesystem` | bool | `true` | Read-only root filesystem |
| `environment` | map(string) | `{}` | Plain environment variables |
| `secrets` | map(string) | `{}` | Variable name to secret ARN |
| `log_retention_days` | number | `30` | Log retention |
| `container_insights` | bool | `false` | CloudWatch Container Insights |
| `tags` | map(string) | `{}` | Extra tags |

## Outputs

| Name | Description |
|---|---|
| `cluster_name` | ECS cluster name |
| `service_name` | ECS service name |
| `execution_role_arn` | Execution role ARN |
| `log_group_name` | Log group name |
