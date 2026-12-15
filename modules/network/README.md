# Module: network

A VPC with one public and one private subnet in each chosen availability zone.

## Safe defaults

- No NAT gateway (it is billed every hour). Private subnets have no route to the internet.
- Subnets do not assign public IP addresses on their own.
- The VPC's default security group has no rules.
- Every resource gets `Owner` and `ManagedBy` tags. `owner` is a required input.

Not included yet: VPC flow logs and network ACLs. Checkov is expected to report flow logs (stage 4);
the decision will be written down there.

## Example

```hcl
module "network" {
  source = "../../modules/network"

  name  = "demo"
  owner = "platform-team"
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
| [aws_default_security_group.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/default_security_group) | resource |
| [aws_internet_gateway.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/internet_gateway) | resource |
| [aws_route_table.private](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table) | resource |
| [aws_route_table.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table) | resource |
| [aws_route_table_association.private](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table_association) | resource |
| [aws_route_table_association.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table_association) | resource |
| [aws_subnet.private](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/subnet) | resource |
| [aws_subnet.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/subnet) | resource |
| [aws_vpc.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| name | Name prefix for every resource in the network, for example "demo". | `string` | n/a | yes |
| owner | Who is responsible for these resources. Written to the Owner tag. | `string` | n/a | yes |
| availability\_zones | Availability zone names to use, for example ["ap-southeast-2a", "ap-southeast-2b"]. Null picks the first az\_count zones of the region. Naming them makes a plan repeatable and lets it run without access to AWS. | `list(string)` | `null` | no |
| az\_count | How many availability zones to spread subnets over (one public and one private subnet per zone). | `number` | `2` | no |
| cidr\_block | IPv4 range of the VPC. Must be between /16 and /20 so it can be split into /24 to /28 subnets. | `string` | `"10.0.0.0/16"` | no |
| tags | Extra tags for every resource. Owner and ManagedBy are always added. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| private\_subnet\_ids | IDs of the private subnets, one per availability zone. |
| public\_subnet\_ids | IDs of the public subnets, one per availability zone. |
| vpc\_cidr\_block | IPv4 range of the VPC. |
| vpc\_id | ID of the VPC. |

<!-- END_TF_DOCS -->
