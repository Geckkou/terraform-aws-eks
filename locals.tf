locals {
  ingress_ports        = var.ingress_ports
  egress_ports         = var.egress_ports
  account_id           = data.aws_caller_identity.current.account_id
  resource_name_prefix = "${var.cluster_name}-${var.resource_tags["Environment"]}"
}

locals {
  node_group_asg_names = {
    for k, ng in aws_eks_node_group.this :
    k => ng.resources[0].autoscaling_groups[0].name
  }
}

locals {
  autoscaling_policy_matrix = var.auto_mode.enabled ? [] : flatten([
    for ng_key, asg_name in local.node_group_asg_names : [
      for period in tolist(coalesce(var.scaling_period, [])) : {
        key        = "${ng_key}-${period}"
        asg_name   = asg_name
        cooldown   = period
        node_group = ng_key
      }
    ]
  ])
}

locals {
  autoscaling_policy_map = {
    for item in local.autoscaling_policy_matrix :
    item.key => item
  }
}

locals {
  # No Auto Mode, vpc-cni e kube-proxy são gerenciados pela AWS nativamente.
  # Instalá-los como add-ons causa conflito e travamento na criação.
  # No Auto Mode, esses add-ons são gerenciados nativamente pela AWS:
  # - CNI / KUBE-PROXY: gerenciados pelo compute_config
  # - CSI: gerenciado pelo storage_config.block_storage
  auto_mode_incompatible_addons = toset(["CNI", "KUBE-PROXY", "CSI"])

  effective_addons = var.auto_mode.enabled ? {
    for k, v in var.eks_addons : k => v
    if !contains(local.auto_mode_incompatible_addons, k)
  } : var.eks_addons
}

locals {
  worker_managed_policies = {
    AmazonEKSWorkerNodePolicy          = data.aws_iam_policy.workers_AmazonEKSWorkerNodePolicy.arn
    AmazonEKS_CNI_Policy               = data.aws_iam_policy.workers_AmazonEKS_CNI_Policy.arn
    AmazonEC2ContainerRegistryReadOnly = data.aws_iam_policy.workers_AmazonEC2ContainerRegistryReadOnly.arn
    AmazonEBSCSIDriverPolicy           = data.aws_iam_policy.workers_AmazonEBSCSIDriverPolicy.arn
    AmazonSSMManagedInstanceCore       = data.aws_iam_policy.workers_AmazonSSMManagedInstanceCore.arn
    CloudWatchAgentServerPolicy        = data.aws_iam_policy.workers_CloudWatchAgentServerPolicy.arn
  }

  worker_iam_policies = merge(
    local.worker_managed_policies,
  )
}