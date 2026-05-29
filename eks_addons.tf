# Modo ASG: aguarda nodes estarem prontos antes de instalar os add-ons
resource "aws_eks_addon" "asg_mode" {
  for_each = var.auto_mode.enabled ? {} : local.effective_addons

  cluster_name = aws_eks_cluster.this.name
  addon_name   = each.value.addon_name

  addon_version            = try(each.value.addon_version, null)
  configuration_values     = try(each.value.configuration_values, null)
  service_account_role_arn = try(each.value.service_account_role_arn, null)

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = try(each.value.resolve_conflicts, "OVERWRITE")

  depends_on = [
    aws_eks_cluster.this,
    aws_eks_node_group.this,
  ]
}

# Auto Mode: não depende de node groups (nodes são provisionados on-demand pela AWS)
resource "aws_eks_addon" "auto_mode" {
  for_each = var.auto_mode.enabled ? local.effective_addons : {}

  cluster_name = aws_eks_cluster.this.name
  addon_name   = each.value.addon_name

  addon_version            = try(each.value.addon_version, null)
  configuration_values     = try(each.value.configuration_values, null)
  service_account_role_arn = try(each.value.service_account_role_arn, null)

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = try(each.value.resolve_conflicts, "OVERWRITE")

  depends_on = [
    aws_eks_cluster.this,
  ]
}
