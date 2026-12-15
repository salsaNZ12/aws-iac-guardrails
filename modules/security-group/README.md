# Module: security-group

A security group that starts closed. Rules are separate resources.

## Safe defaults

- No rules means no inbound and no outbound traffic.
- Every rule needs a description and exactly one source or destination
  (`cidr_ipv4` or `referenced_security_group_id`).
- A second layer on top of the policy checks: opening a port to `0.0.0.0/0` is rejected unless it is
  a single port, 80 or 443. The module refuses it at `terraform validate` and `plan` time.
- Only IPv4 CIDR sources are supported for now.

## Example

```hcl
module "web_sg" {
  source = "../../modules/security-group"

  name        = "demo-web"
  description = "Web tier: HTTPS from the internet"
  vpc_id      = module.network.vpc_id
  owner       = "platform-team"

  ingress_rules = [
    {
      description = "HTTPS from the internet"
      from_port   = 443
      to_port     = 443
      cidr_ipv4   = "0.0.0.0/0"
    },
  ]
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
| [aws_security_group.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_vpc_security_group_egress_rule.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_ingress_rule) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| description | What this security group is for. Required, and it cannot be changed later without replacing the group. | `string` | n/a | yes |
| name | Name of the security group, for example "demo-api". | `string` | n/a | yes |
| owner | Who is responsible for this security group. Written to the Owner tag. | `string` | n/a | yes |
| vpc\_id | ID of the VPC that will contain the security group. | `string` | n/a | yes |
| egress\_rules | Outbound rules, in the same shape as ingress\_rules. The default is no outbound traffic at all, so add the rules the workload really needs. | ```list(object({ description = string protocol = optional(string, "tcp") from_port = optional(number) to_port = optional(number) cidr_ipv4 = optional(string) referenced_security_group_id = optional(string) }))``` | `[]` | no |
| ingress\_rules | Inbound rules. Each rule needs a description and exactly one source: cidr\_ipv4 or referenced\_security\_group\_id. Ports are required unless protocol is "-1" (all traffic). The default is no inbound traffic at all. | ```list(object({ description = string protocol = optional(string, "tcp") from_port = optional(number) to_port = optional(number) cidr_ipv4 = optional(string) referenced_security_group_id = optional(string) }))``` | `[]` | no |
| tags | Extra tags. Owner and ManagedBy are always added. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| arn | ARN of the security group. |
| id | ID of the security group. |

<!-- END_TF_DOCS -->
