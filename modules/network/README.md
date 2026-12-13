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

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | string | required | Name prefix, 1 to 32 characters (`a-z`, `0-9`, `-`) |
| `owner` | string | required | Written to the `Owner` tag |
| `cidr_block` | string | `10.0.0.0/16` | VPC range, prefix length /16 to /20 |
| `az_count` | number | `2` | Availability zones used (2 or 3) |
| `availability_zones` | list(string) | `null` | Zone names to use. Null picks the first `az_count` zones of the region. Naming them lets a plan run without AWS access. |
| `tags` | map(string) | `{}` | Extra tags |

## Outputs

| Name | Description |
|---|---|
| `vpc_id` | ID of the VPC |
| `vpc_cidr_block` | IPv4 range of the VPC |
| `public_subnet_ids` | Public subnet IDs |
| `private_subnet_ids` | Private subnet IDs |
