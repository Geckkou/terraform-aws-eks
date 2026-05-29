resource "aws_security_group" "eks" {
  vpc_id      = data.aws_vpc.eks_vpc.id
  name        = "${var.cluster_name}-sg"
  description = "Security group for EKS Cluster"

  dynamic "ingress" {
    for_each = local.ingress_ports
    content {
      description = "Allow Inbound"
      from_port   = ingress.value
      to_port     = ingress.value
      protocol    = "tcp"
      cidr_blocks = var.ingress_cidrs
    }
  }

  dynamic "egress" {
    for_each = local.egress_ports
    content {
      description = "Allow Outbound"
      from_port   = egress.value
      to_port     = egress.value
      protocol    = -1
      cidr_blocks = var.egress_cidrs
    }
  }

  lifecycle {
    create_before_destroy = true
  }

  tags = merge(var.resource_tags, {
    "Name"                                      = "${var.cluster_name}-eks-cluster-sg"
    "kubernetes.io/cluster/${var.cluster_name}" = "owned"
  })
}