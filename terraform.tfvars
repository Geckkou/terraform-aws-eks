##PROJECT CONFIGURATION
cluster_name = "eks"


## CLOUDWATCH CONFIGURATION
cluster_log_retention_in_days = 7
scaling_period                = [600, 1200, 1800]


## NETWORK CONFIGURATION
vpc_filter_key            = "Name"
vpc_filter                = "vpc-dev-hmg"
private_subnet_filter_key = "Tier"
private_subnet_filter     = "private"


## SECURITY GROUP CONFIGURATION
ingress_cidrs = ["10.0.0.0/8"]
ingress_ports = [443]
egress_cidrs  = ["0.0.0.0/0"]
egress_ports  = [0]


## Cluster Configuration
cluster = {
  version                   = "1.34"
  enabled_cluster_log_types = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
  endpoint_private_access   = true
  endpoint_public_access    = false
  service_ipv4_cidr         = "172.20.0.0/16"
}

node_groups = {
  infra = {
    desired_size = 3
    min_size     = 3
    max_size     = 6
    labels = {
      Role = "worker"
    }

    capacity_type  = "ON_DEMAND"
    ami_id         = "ami-0118b0c5498e4b68b" #amazon-eks-node-al2023-x86_64-standard-1.34-v20251007
    instance_types = ["t3a.large"]
    device_name    = "/dev/xvda"
    volume_type    = "gp3"
    volume_size    = 20
  }
}


## IAM CONFIGURATION
additional_iam_policy_arns = []