resource "aws_eks_cluster" "this" {
  name     = "${local.resource_name_prefix}-cluster"
  version  = var.cluster.version
  role_arn = aws_iam_role.cluster.arn

  bootstrap_self_managed_addons = var.auto_mode.enabled ? false : true

  dynamic "access_config" {
    for_each = var.auto_mode.enabled ? [1] : []
    content {
      authentication_mode = "API_AND_CONFIG_MAP"
    }
  }

  enabled_cluster_log_types = var.cluster.enabled_cluster_log_types

  vpc_config {
    subnet_ids              = data.aws_subnets.private.ids
    security_group_ids      = [aws_security_group.eks.id]
    endpoint_private_access = var.cluster.endpoint_private_access
    endpoint_public_access  = var.cluster.endpoint_public_access
  }

  kubernetes_network_config {
    service_ipv4_cidr = var.cluster.service_ipv4_cidr

    dynamic "elastic_load_balancing" {
      for_each = var.auto_mode.enabled ? [1] : []
      content {
        enabled = true
      }
    }
  }

  dynamic "compute_config" {
    for_each = var.auto_mode.enabled ? [1] : []
    content {
      enabled       = true
      node_pools    = var.auto_mode.node_pools
      node_role_arn = aws_iam_role.auto_mode_nodes[0].arn
    }
  }

  dynamic "storage_config" {
    for_each = var.auto_mode.enabled ? [1] : []
    content {
      block_storage {
        enabled = true
      }
    }
  }

  encryption_config {
    resources = ["secrets"]
    provider {
      key_arn = aws_kms_key.eks.arn
    }
  }

  timeouts {
    create = "25m"
    delete = "25m"
  }

  depends_on = [
    aws_cloudwatch_log_group.cluster,
    aws_iam_role_policy_attachment.cluster
  ]
}