# TFLint settings. Run it with:  .\scripts\lint.ps1   (see docs/adr/0012-tflint.md)

config {
  # Modules are called by relative path, so no "terraform init" is needed before linting.
  call_module_type = "local"
}

# The rules that ship inside TFLint: unused variables, missing types, deprecated syntax,
# required_version and required_providers, and similar. "recommended" is the standard preset.
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

# AWS-specific rules (for example an instance type or a parameter value that does not exist).
# The version is pinned here, because the plugin is downloaded when the script runs and cannot
# be pinned by digest. TFLint checks the signature of plugins from terraform-linters.
# Update the version with SOP-6.
plugin "aws" {
  enabled = true
  version = "0.50.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}
