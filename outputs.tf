# Outputs 
output "cluster_name" {
  description = "Nome do cluster Kubernetes."
  value       = aws_eks_cluster.this.id
}

output "cluster_endpoint" {
  description = "Endpoint da API do cluster Kubernetes."
  value       = aws_eks_cluster.this.endpoint
}

output "cluster_arn" {
  description = "EKS Cluster ARN"
  value       = aws_eks_cluster.this.arn
}

output "eks_addons" {
  description = "Installed EKS addons"
  value       = merge(aws_eks_addon.asg_mode, aws_eks_addon.auto_mode)
}

output "cluster_certificate_authority" {
  description = "Cluster Certificate Authority"
  value       = aws_eks_cluster.this.certificate_authority.0.data
}

output "oidc_provider_url" {
  description = "OIDC Provider URL"
  value       = aws_iam_openid_connect_provider.oidc.url
}

output "oidc_provider_arn" {
  description = "OIDC Provider ARN"
  value       = aws_iam_openid_connect_provider.oidc.arn
}

output "security_group_id" {
  description = "Security Group ID"
  value       = aws_eks_cluster.this.vpc_config.0.cluster_security_group_id
}

output "node_groups" {
  description = "Full EKS node group objects"
  value       = aws_eks_node_group.this
}

output "node_group_ids" {
  description = "Map of EKS node group IDs keyed by node group name"
  value = {
    for k, ng in aws_eks_node_group.this :
    k => ng.id
  }
}

output "node_group_asg_names" {
  description = "Map of node group keys to Auto Scaling Group names"
  value       = local.node_group_asg_names
}

output "node_role_arn" {
  description = "Node Role ARN"
  value       = aws_iam_role.workers.arn
}

output "node_role_name" {
  description = "Node Role name"
  value       = aws_iam_role.workers.name
}

output "node_instance_profile" {
  description = "Node Instance Profile"
  value       = aws_iam_instance_profile.workers.name
}

output "vpc_id" {
  value       = data.aws_vpc.eks_vpc.id
  description = "ID da VPC"
}

output "private_subnets_ids" {
  value       = data.aws_subnets.private.ids
  description = "IDs das Subnets Privadas"
}

output "auto_mode_node_role_arn" {
  description = "ARN da role IAM dos nodes do EKS Auto Mode. Null quando auto_mode.enabled = false."
  value       = var.auto_mode.enabled ? aws_iam_role.auto_mode_nodes[0].arn : null
}