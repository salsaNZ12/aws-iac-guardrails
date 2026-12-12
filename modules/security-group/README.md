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

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | string | required | Group name, 1 to 32 characters |
| `description` | string | required | What the group is for |
| `vpc_id` | string | required | VPC that contains the group |
| `owner` | string | required | Written to the `Owner` tag |
| `ingress_rules` | list(object) | `[]` | Inbound rules |
| `egress_rules` | list(object) | `[]` | Outbound rules |
| `tags` | map(string) | `{}` | Extra tags |

## Outputs

| Name | Description |
|---|---|
| `id` | Security group ID |
| `arn` | Security group ARN |
