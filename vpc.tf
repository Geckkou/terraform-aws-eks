# Retrieve  VPC
data "aws_vpc" "eks_vpc" {
  filter {
    name   = "tag:${var.vpc_filter_key}"
    values = [var.vpc_filter]
  }
}

# Retrieve private subnet
data "aws_subnets" "private" {
  filter {
    name   = "tag:${var.private_subnet_filter_key}"
    values = [var.private_subnet_filter]
  }
}