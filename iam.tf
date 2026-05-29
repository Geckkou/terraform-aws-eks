## Auto Mode Node Role
resource "aws_iam_role" "auto_mode_nodes" {
  count = var.auto_mode.enabled ? 1 : 0

  name                  = "${var.cluster_name}-auto-mode-node-role"
  description           = "Role for EKS Auto Mode managed nodes"
  force_detach_policies = true
  assume_role_policy    = data.aws_iam_policy_document.auto_mode_nodes[0].json
}

resource "aws_iam_role_policy_attachment" "auto_mode_nodes" {
  for_each = var.auto_mode.enabled ? {
    minimal  = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodeMinimalPolicy"
    ecr_pull = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly"
  } : {}

  role       = aws_iam_role.auto_mode_nodes[0].name
  policy_arn = each.value
}

## EKS OIDC Provider
resource "aws_iam_openid_connect_provider" "oidc" {
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.oidc.certificates[0].sha1_fingerprint]
  url             = data.tls_certificate.oidc.url
}

resource "aws_iam_role" "cluster" {
  name                  = "${var.cluster_name}-cluster-role"
  description           = "Allow cluster to manage nodes"
  force_detach_policies = true
  assume_role_policy    = data.aws_iam_policy_document.cluster.json
}

resource "aws_iam_role" "workers" {
  name                  = "${var.cluster_name}-worker-role"
  description           = "Allow cluster to manage ec2 nodes"
  force_detach_policies = true
  assume_role_policy    = data.aws_iam_policy_document.workers.json
}

resource "aws_iam_instance_profile" "workers" {
  name_prefix = aws_eks_cluster.this.name
  role        = aws_iam_role.workers.name

  lifecycle {
    create_before_destroy = true
  }
}

## -----------------CLUSTER POLICY ATTACHMENT-----------------
resource "aws_iam_role_policy_attachment" "cluster" {
  for_each = toset(concat(
    [
      data.aws_iam_policy.AmazonEKSClusterPolicy.arn,
      data.aws_iam_policy.AmazonEKSVPCResourceController.arn,
    ],
    var.auto_mode.enabled ? [
      "arn:aws:iam::aws:policy/AmazonEKSComputePolicy",
      "arn:aws:iam::aws:policy/AmazonEKSBlockStoragePolicy",
      "arn:aws:iam::aws:policy/AmazonEKSLoadBalancingPolicy",
      "arn:aws:iam::aws:policy/AmazonEKSNetworkingPolicy",
    ] : []
  ))

  role       = aws_iam_role.cluster.name
  policy_arn = each.key
}

## -----------------WORKERS POLICY ATTACHMENT-----------------
resource "aws_iam_role_policy_attachment" "workers" {
  for_each = local.worker_iam_policies

  role       = aws_iam_role.workers.name
  policy_arn = each.value
}

# Attach additional IAM policies
resource "aws_iam_role_policy_attachment" "additional_policies" {
  count = length(var.additional_iam_policy_arns)

  policy_arn = var.additional_iam_policy_arns[count.index]
  role       = aws_iam_role.workers.name
}