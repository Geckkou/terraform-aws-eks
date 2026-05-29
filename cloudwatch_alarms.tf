# EKS Logging
resource "aws_cloudwatch_log_group" "cluster" {
  name              = "/aws/eks/${local.resource_name_prefix}/cluster"
  retention_in_days = var.cluster_log_retention_in_days

  lifecycle {
    prevent_destroy = false
  }
}

resource "aws_cloudwatch_metric_alarm" "memory_utilization" {
  for_each = var.auto_mode.enabled ? {} : local.autoscaling_policy_map

  alarm_name        = "${local.resource_name_prefix}-${each.key}-node-memory-utilization-alarm"
  alarm_description = "This metric checks for node memory usage above 80%"

  namespace           = "ContainerInsights"
  metric_name         = "Node_Memory_Utilization"
  statistic           = "Average"
  comparison_operator = "GreaterThanOrEqualToThreshold"

  threshold           = 80
  period              = 60
  evaluation_periods  = 2
  datapoints_to_alarm = 1
  treat_missing_data  = "notBreaching"

  alarm_actions = [
    aws_autoscaling_policy.memory_autopolicy_up[each.key].arn
  ]

  ok_actions = [
    aws_autoscaling_policy.memory_autopolicy_down[each.key].arn
  ]

  dimensions = {
    ClusterName          = aws_eks_cluster.this.name
    AutoScalingGroupName = each.value.asg_name
  }

  depends_on = [
    aws_eks_node_group.this
  ]
}