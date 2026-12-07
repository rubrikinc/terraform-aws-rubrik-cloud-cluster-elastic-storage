mock_provider "aws" {
  mock_data "aws_subnet" {
    defaults = {
      availability_zone = "us-west-2a"
      cidr_block        = "10.0.2.0/24"
      vpc_id            = "vpc-0123456789abcdef0"
    }
  }

  mock_data "aws_region" {
    defaults = { id = "us-west-2" }
  }

  mock_resource "aws_instance" {
    defaults = { private_ip = "10.0.2.20" }
  }
}

mock_provider "polaris" {}
mock_provider "time" {}
mock_provider "tls" {}

variables {
  admin_email                                       = "admin@example.com"
  aws_ami_filter                                    = ["rubrik-mp-cc-9*"]
  aws_cloud_cluster_ec2_instance_profile_name       = "test-instance-profile"
  aws_cloud_cluster_ec2_instance_profile_precreated = true
  aws_image_id                                      = "ami-0123456789abcdef0"
  aws_subnet_id                                     = "subnet-0123456789abcdef0"
  create_s3_vpc_endpoint                            = false
  dns_search_domain                                 = ["example.com"]
  number_of_nodes                                   = 1
  split_disk                                        = false
}

run "uses_generated_ssh_key_by_default" {
  state_key = "generated-key"

  assert {
    condition = (
      length(tls_private_key.cc-key) == 1 &&
      length(aws_secretsmanager_secret.cces-private-key) == 1 &&
      length(aws_secretsmanager_secret_version.cces-private-key-value) == 1 &&
      alltrue([for node in module.cluster_nodes.instances : node.key_name == "${var.cluster_name}.key-pair"])
    )
    error_message = "The default deployment must generate, store, and attach the SSH key."
  }
}

run "removes_managed_ssh_key_when_disabled" {
  state_key = "generated-key"

  variables {
    aws_create_key_pair = false
  }

  assert {
    condition = (
      length(tls_private_key.cc-key) == 0 &&
      length(aws_secretsmanager_secret.cces-private-key) == 0 &&
      length(aws_secretsmanager_secret_version.cces-private-key-value) == 0 &&
      module.aws_key_pair.key_pair_name == "" &&
      local.cluster_node_config.key_pair_name == null
    )
    error_message = "Disabling SSH key creation must remove the managed key resources and clear the configured key name."
  }

  assert {
    condition     = output.secrets_manager_private_key_name == null && output.secrets_manager_get_ssh_key_command == null
    error_message = "Disabling SSH key creation must clear the SSH key outputs."
  }
}

run "launches_without_an_ssh_key_when_disabled" {
  state_key = "keyless"

  variables {
    aws_create_key_pair = false
    aws_key_pair_name   = "ignored-custom-name"
  }

  # Check the configured key name; the AWS mock fills computed instance attributes.
  assert {
    condition = (
      length(tls_private_key.cc-key) == 0 &&
      length(aws_secretsmanager_secret.cces-private-key) == 0 &&
      length(aws_secretsmanager_secret_version.cces-private-key-value) == 0 &&
      module.aws_key_pair.key_pair_name == "" &&
      local.cluster_node_config.key_pair_name == null
    )
    error_message = "The keyless deployment must not generate, store, or attach an SSH key."
  }

  assert {
    condition     = output.secrets_manager_private_key_name == null && output.secrets_manager_get_ssh_key_command == null
    error_message = "The keyless deployment must not expose SSH key outputs."
  }
}
