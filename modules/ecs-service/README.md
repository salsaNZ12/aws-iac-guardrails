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

<!-- BEGIN_TF_DOCS -->

## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.9 |
| aws | ~> 6.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_cloudwatch_log_group.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_group) | resource |
| [aws_ecs_cluster.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ecs_cluster) | resource |
| [aws_ecs_service.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ecs_service) | resource |
| [aws_ecs_task_definition.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ecs_task_definition) | resource |
| [aws_iam_role.execution](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.read_secrets](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy_attachment.execution](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| container\_port | Port the container listens on. | `number` | n/a | yes |
| image | Container image including a specific tag or a digest, for example "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/app:1.0.0". | `string` | n/a | yes |
| name | Name of the cluster, task and service, for example "demo-api". | `string` | n/a | yes |
| owner | Who is responsible for this service. Written to the Owner tag. | `string` | n/a | yes |
| security\_group\_ids | Security groups for the tasks. Allow the container port from the load balancer only. | `list(string)` | n/a | yes |
| subnet\_ids | Subnets for the tasks. | `list(string)` | n/a | yes |
| assign\_public\_ip | Give each task a public IP. Without a NAT gateway or VPC endpoints, tasks in public subnets need this to pull the image. | `bool` | `false` | no |
| container\_insights | Turn on CloudWatch Container Insights for the cluster. Adds CloudWatch cost. | `bool` | `false` | no |
| cpu | Task CPU units (256, 512, 1024, ...). Must be a valid Fargate pair with memory. | `number` | `256` | no |
| cpu\_architecture | CPU architecture of the image. | `string` | `"X86_64"` | no |
| desired\_count | How many tasks to run. | `number` | `1` | no |
| environment | Plain environment variables. Never put secrets here. | `map(string)` | `{}` | no |
| health\_check\_grace\_period\_seconds | Seconds to ignore failing load balancer health checks after a task starts. Used only with target\_group\_arn. | `number` | `60` | no |
| log\_retention\_days | Days to keep container logs. | `number` | `30` | no |
| memory | Task memory in MiB. Must be a valid Fargate pair with cpu. | `number` | `512` | no |
| read\_only\_root\_filesystem | Mount the container's root filesystem read-only. Turn off only if the image must write to it. | `bool` | `true` | no |
| secrets | Secrets as a map of environment variable name to the ARN of an AWS Secrets Manager secret or SSM parameter. | `map(string)` | `{}` | no |
| tags | Extra tags. Owner and ManagedBy are always added. | `map(string)` | `{}` | no |
| target\_group\_arn | Load balancer target group to register the tasks with. Null means no load balancer. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| cluster\_name | Name of the ECS cluster. |
| execution\_role\_arn | ARN of the task execution role. |
| log\_group\_name | Name of the CloudWatch log group. |
| service\_name | Name of the ECS service. |

<!-- END_TF_DOCS -->
