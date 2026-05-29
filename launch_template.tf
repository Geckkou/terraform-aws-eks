resource "aws_launch_template" "nodes" {
  for_each = var.auto_mode.enabled ? {} : var.node_groups

  name_prefix   = "${local.resource_name_prefix}-node-template-${each.key}-"
  description   = "Launch Template para criação dos Nodes EKS"
  image_id      = lookup(each.value, "ami_id", nonsensitive(data.aws_ssm_parameter.eks_ami_release_version[0].value))
  instance_type = each.value.instance_types[0]

  update_default_version = true

  monitoring {
    enabled = true
  }

  lifecycle {
    create_before_destroy = true
  }

  vpc_security_group_ids = [
    aws_eks_cluster.this.vpc_config.0.cluster_security_group_id
  ]

  block_device_mappings {
    device_name = each.value.device_name

    ebs {
      volume_type           = each.value.volume_type
      volume_size           = each.value.volume_size
      delete_on_termination = true
      encrypted             = true
    }
  }

  user_data = base64encode(
    templatefile("${path.module}/templates/userdata.tpl", {
      CLUSTER_NAME   = "${aws_eks_cluster.this.id}"
      B64_CLUSTER_CA = "${aws_eks_cluster.this.certificate_authority.0.data}"
      API_SERVER_URL = "${aws_eks_cluster.this.endpoint}"
      SERVICE_CIDR   = "${var.cluster.service_ipv4_cidr}"
    })
  )

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    instance_metadata_tags      = "enabled"
  }


  tag_specifications {
    resource_type = "instance"
    tags          = var.resource_tags
  }
}