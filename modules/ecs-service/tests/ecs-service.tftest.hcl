# Tests for the ecs-service module, with a mocked AWS provider (no AWS account, nothing is created).
# Run them with scripts/test-modules.ps1 or `terraform test` in this folder.
# These tests prove the module's own logic (Fargate settings, read-only filesystem, secrets by reference,
# options, tags, validation). The region is a data source, so it is given a fixed value for the plan.
# The IAM policy documents are built by data sources: the mock gives them a fixed, valid JSON document
# (the provider refuses a policy that is not JSON) and their real contents are not asserted here.

mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"sts:AssumeRole\",\"Resource\":\"*\"}]}"
    }
  }
}

override_data {
  target          = data.aws_region.current
  override_during = plan

  values = {
    region = "ap-southeast-2"
  }
}

variables {
  name               = "demo-api"
  owner              = "platform-team"
  image              = "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/app:1.0.0"
  container_port     = 8000
  subnet_ids         = ["subnet-aaaa1111"]
  security_group_ids = ["sg-0123456789abcdef0"]
}

run "secure_defaults" {
  command = plan

  assert {
    condition     = contains(aws_ecs_task_definition.this.requires_compatibilities, "FARGATE") && aws_ecs_task_definition.this.network_mode == "awsvpc"
    error_message = "the task should be a Fargate task in awsvpc mode"
  }

  assert {
    condition     = tostring(aws_ecs_task_definition.this.cpu) == "256" && tostring(aws_ecs_task_definition.this.memory) == "512"
    error_message = "256 CPU units and 512 MiB by default"
  }

  assert {
    condition     = one(aws_ecs_task_definition.this.runtime_platform).cpu_architecture == "X86_64" && one(aws_ecs_task_definition.this.runtime_platform).operating_system_family == "LINUX"
    error_message = "Linux on X86_64 by default"
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this.container_definitions)[0].readonlyRootFilesystem == true
    error_message = "the root filesystem should be read-only by default"
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this.container_definitions)[0].image == "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/app:1.0.0" && jsondecode(aws_ecs_task_definition.this.container_definitions)[0].name == "demo-api" && jsondecode(aws_ecs_task_definition.this.container_definitions)[0].essential == true
    error_message = "the container should use the given image and be essential"
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this.container_definitions)[0].portMappings[0].containerPort == 8000 && length(jsondecode(aws_ecs_task_definition.this.container_definitions)[0].environment) == 0 && length(jsondecode(aws_ecs_task_definition.this.container_definitions)[0].secrets) == 0
    error_message = "one port, and no environment variables or secrets by default"
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this.container_definitions)[0].logConfiguration.options["awslogs-group"] == "/ecs/demo-api" && jsondecode(aws_ecs_task_definition.this.container_definitions)[0].logConfiguration.options["awslogs-region"] == "ap-southeast-2"
    error_message = "logs should go to the module's own log group"
  }

  assert {
    condition     = aws_ecs_service.this.desired_count == 1 && aws_ecs_service.this.launch_type == "FARGATE"
    error_message = "one Fargate task by default"
  }

  assert {
    condition     = one(aws_ecs_service.this.network_configuration).assign_public_ip == false
    error_message = "tasks should not get a public IP by default"
  }

  assert {
    condition     = one(aws_ecs_service.this.deployment_circuit_breaker).enable == true && one(aws_ecs_service.this.deployment_circuit_breaker).rollback == true
    error_message = "a failing deployment should roll back"
  }

  assert {
    condition     = aws_ecs_service.this.health_check_grace_period_seconds == null && length(aws_ecs_service.this.load_balancer) == 0
    error_message = "no load balancer and no grace period by default"
  }

  assert {
    condition     = length(aws_iam_role_policy.read_secrets) == 0
    error_message = "no secret-reading policy when there are no secrets"
  }

  assert {
    condition     = one(aws_ecs_cluster.this.setting).name == "containerInsights" && one(aws_ecs_cluster.this.setting).value == "disabled"
    error_message = "Container Insights should be off by default"
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.name == "/ecs/demo-api" && aws_cloudwatch_log_group.this.retention_in_days == 30
    error_message = "log group name and 30 days of retention"
  }

  assert {
    condition     = alltrue([for t in [aws_cloudwatch_log_group.this.tags, aws_iam_role.execution.tags, aws_ecs_cluster.this.tags, aws_ecs_task_definition.this.tags, aws_ecs_service.this.tags] : t["Owner"] == "platform-team" && t["ManagedBy"] == "terraform"])
    error_message = "every resource should carry Owner and ManagedBy tags"
  }
}

run "a_writable_root_filesystem_is_opt_in" {
  command = plan

  variables {
    read_only_root_filesystem = false
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this.container_definitions)[0].readonlyRootFilesystem == false
    error_message = "the input should switch the read-only flag off"
  }
}

run "secrets_are_passed_by_reference_and_a_policy_is_added" {
  command = plan

  variables {
    secrets = { DB_PASSWORD = "arn:aws:secretsmanager:ap-southeast-2:123456789012:secret:db-abc123" }
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this.container_definitions)[0].secrets[0].name == "DB_PASSWORD" && jsondecode(aws_ecs_task_definition.this.container_definitions)[0].secrets[0].valueFrom == "arn:aws:secretsmanager:ap-southeast-2:123456789012:secret:db-abc123"
    error_message = "the secret should be passed by its ARN"
  }

  assert {
    condition     = length(aws_iam_role_policy.read_secrets) == 1 && aws_iam_role_policy.read_secrets[0].name == "read-secrets"
    error_message = "exactly one read-secrets policy should exist"
  }
}

run "plain_environment_variables_are_passed" {
  command = plan

  variables {
    environment = { LOG_LEVEL = "info" }
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this.container_definitions)[0].environment[0].name == "LOG_LEVEL" && jsondecode(aws_ecs_task_definition.this.container_definitions)[0].environment[0].value == "info"
    error_message = "the variable should reach the container"
  }
}

run "a_load_balancer_is_attached_when_a_target_group_is_given" {
  command = plan

  variables {
    target_group_arn = "arn:aws:elasticloadbalancing:ap-southeast-2:123456789012:targetgroup/demo/0123456789abcdef"
  }

  assert {
    condition     = length(aws_ecs_service.this.load_balancer) == 1 && one(aws_ecs_service.this.load_balancer).target_group_arn == "arn:aws:elasticloadbalancing:ap-southeast-2:123456789012:targetgroup/demo/0123456789abcdef"
    error_message = "the service should register with the target group"
  }

  assert {
    condition     = one(aws_ecs_service.this.load_balancer).container_name == "demo-api" && one(aws_ecs_service.this.load_balancer).container_port == 8000
    error_message = "the container name and port should match"
  }

  assert {
    condition     = aws_ecs_service.this.health_check_grace_period_seconds == 60
    error_message = "the default grace period should apply with a load balancer"
  }
}

run "a_public_ip_is_opt_in" {
  command = plan

  variables {
    assign_public_ip = true
  }

  assert {
    condition     = one(aws_ecs_service.this.network_configuration).assign_public_ip == true
    error_message = "the input should reach the service"
  }
}

run "arm_and_larger_sizes_follow_the_inputs" {
  command = plan

  variables {
    cpu_architecture = "ARM64"
    cpu              = 512
    memory           = 1024
    desired_count    = 2
  }

  assert {
    condition     = one(aws_ecs_task_definition.this.runtime_platform).cpu_architecture == "ARM64" && tostring(aws_ecs_task_definition.this.cpu) == "512" && tostring(aws_ecs_task_definition.this.memory) == "1024" && aws_ecs_service.this.desired_count == 2
    error_message = "the inputs should reach the task and the service"
  }
}

run "container_insights_is_opt_in" {
  command = plan

  variables {
    container_insights = true
  }

  assert {
    condition     = one(aws_ecs_cluster.this.setting).value == "enabled"
    error_message = "the input should turn Container Insights on"
  }
}

run "extra_tags_cannot_replace_the_owner" {
  command = plan

  variables {
    tags = { Owner = "someone-else", Team = "payments" }
  }

  assert {
    condition     = aws_ecs_cluster.this.tags["Owner"] == "platform-team" && aws_ecs_cluster.this.tags["Team"] == "payments"
    error_message = "the owner input must win over an Owner tag passed in tags"
  }
}

run "rejects_the_latest_tag" {
  command = plan

  variables {
    image = "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/app:latest"
  }

  expect_failures = [var.image]
}

run "a_digest_is_accepted_as_a_pinned_image" {
  command = plan

  variables {
    image = "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/app@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this.container_definitions)[0].image == "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/app@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    error_message = "an image pinned by digest should reach the container"
  }
}

run "a_registry_with_a_port_and_a_tag_is_accepted" {
  command = plan

  variables {
    image = "localhost:5000/app:1.0.0"
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this.container_definitions)[0].image == "localhost:5000/app:1.0.0"
    error_message = "a registry port must not be mistaken for a tag"
  }
}

run "rejects_an_image_with_no_tag" {
  command = plan

  variables {
    image = "nginx"
  }

  expect_failures = [var.image]
}

run "rejects_a_registry_image_with_no_tag" {
  command = plan

  variables {
    image = "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/app"
  }

  expect_failures = [var.image]
}

run "rejects_a_registry_with_a_port_and_no_tag" {
  command = plan

  variables {
    image = "localhost:5000/app"
  }

  expect_failures = [var.image]
}

run "rejects_a_digest_that_is_too_short" {
  command = plan

  variables {
    image = "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/app@sha256:abc123"
  }

  expect_failures = [var.image]
}

run "rejects_an_uppercase_name" {
  command = plan

  variables {
    name = "Demo-api"
  }

  expect_failures = [var.name]
}

run "rejects_a_blank_owner" {
  command = plan

  variables {
    owner = "   "
  }

  expect_failures = [var.owner]
}

run "rejects_no_subnet" {
  command = plan

  variables {
    subnet_ids = []
  }

  expect_failures = [var.subnet_ids]
}

run "rejects_no_security_group" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "rejects_an_unknown_cpu_architecture" {
  command = plan

  variables {
    cpu_architecture = "ARM"
  }

  expect_failures = [var.cpu_architecture]
}
