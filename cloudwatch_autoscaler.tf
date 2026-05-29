resource "aws_autoscaling_policy" "memory_autopolicy_up" {
  for_each = var.auto_mode.enabled ? {} : local.autoscaling_policy_map

  name                   = "${each.key}-memory-autopolicy-up"
  autoscaling_group_name = each.value.asg_name

  adjustment_type    = "ChangeInCapacity"
  policy_type        = "SimpleScaling"
  scaling_adjustment = 1
  cooldown           = each.value.cooldown
}

resource "aws_autoscaling_policy" "memory_autopolicy_down" {
  for_each = var.auto_mode.enabled ? {} : local.autoscaling_policy_map

  name                   = "${each.key}-memory-autopolicy-down"
  autoscaling_group_name = each.value.asg_name

  adjustment_type    = "ChangeInCapacity"
  policy_type        = "SimpleScaling"
  scaling_adjustment = -1
  cooldown           = each.value.cooldown
}

resource "aws_autoscaling_policy" "eks" {
  for_each = var.auto_mode.enabled ? {} : local.node_group_asg_names

  name                   = "${each.key}-cpu-target-tracking"
  autoscaling_group_name = each.value
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }

    target_value = 80.0
  }
}