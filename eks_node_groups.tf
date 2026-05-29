resource "aws_eks_node_group" "this" {
  for_each = var.auto_mode.enabled ? {} : var.node_groups

  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "${local.resource_name_prefix}-workers-${each.key}"
  node_role_arn   = aws_iam_role.workers.arn
  subnet_ids      = data.aws_subnets.private.ids
  capacity_type   = each.value.capacity_type

  launch_template {
    id      = aws_launch_template.nodes[each.key].id
    version = aws_launch_template.nodes[each.key].latest_version
  }

  scaling_config {
    desired_size = each.value.desired_size
    min_size     = each.value.min_size
    max_size     = each.value.max_size
  }

  labels = each.value.labels

  update_config {
    max_unavailable = 1
  }

  lifecycle {
    create_before_destroy = true
  }

  timeouts {
    create = "20m"
    delete = "20m"
  }

  depends_on = [
    aws_iam_role_policy_attachment.workers,
    aws_iam_role_policy_attachment.additional_policies,
  ]
}