# Terraform AWS EKS Module

## Visão Geral

Este módulo Terraform provisiona um **cluster Amazon EKS** seguindo boas práticas da AWS. Suporta dois modos de operação:

| Modo | Quando usar |
|------|-------------|
| **ASG-based** (padrão) | Controle total sobre nodes: AMI customizada, user data, scaling explícito |
| **EKS Auto Mode** | AWS gerencia o compute automaticamente — sem node groups, sem launch templates |

---

## Features

### Cluster EKS
- Criação do cluster EKS com logs do control plane configuráveis
- Criptografia de Secrets com KMS (rotação automática habilitada)
- Endpoint público/privado configurável
- CloudWatch Log Group com retenção configurável
- OIDC Provider habilitado para IRSA

### Modo ASG-based (padrão)
- Suporte a múltiplos node groups (`for_each`)
- Launch Templates customizados com IMDSv2 obrigatório e EBS criptografado
- Target Tracking Scaling por CPU
- Simple Scaling por memória via Container Insights
- Cooldowns configuráveis por período
- Alarmes CloudWatch integrados

### Modo EKS Auto Mode
- AWS gerencia provisionamento e lifecycle dos nodes
- Node pools configuráveis (`general-purpose`, `system` por padrão)
- EBS block storage gerenciado automaticamente via `storage_config`
- Elastic Load Balancing integrado
- IAM role dedicado com políticas mínimas (`AmazonEKSWorkerNodeMinimalPolicy`, `AmazonEC2ContainerRegistryPullOnly`)
- Add-ons incompatíveis (`vpc-cni`, `kube-proxy`, `aws-ebs-csi-driver`) removidos automaticamente — são gerenciados nativamente pela AWS
- Autenticação configurada automaticamente para `API_AND_CONFIG_MAP` (obrigatório pelo Auto Mode)
- Trust policy do cluster role inclui `sts:TagSession` (obrigatório pelo Auto Mode)

### Segurança
- IAM com separação clara: role do cluster e role dos workers
- IMDSv2 obrigatório nos nodes (modo ASG)
- Security Groups controlados por variáveis com validação de CIDR
- Criptografia EBS e Secrets
- Descoberta de VPC e subnets via data sources (sem hardcode de IDs)

---

## Exemplo de Uso — Modo ASG (padrão)

```hcl
module "eks" {
  source = "./iac-terraform-aws-eks"

  cluster_name = "<cluster-name>"

  cluster = {
    version                   = "1.34"
    enabled_cluster_log_types = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
    endpoint_private_access   = true
    endpoint_public_access    = false
    service_ipv4_cidr         = "172.20.0.0/16"
  }

  node_groups = {
    general = {
      desired_size   = 3
      min_size       = 2
      max_size       = 6
      capacity_type  = "ON_DEMAND"
      instance_types = ["t3a.large"]
      labels         = { role = "general" }
      device_name    = "/dev/xvda"
      volume_type    = "gp3"
      volume_size    = 20
    }
  }

  cluster_log_retention_in_days = 7
  scaling_period                = [600, 1200, 1800]

  vpc_filter_key            = "Name"
  vpc_filter                = "<vpc-name>"
  private_subnet_filter_key = "Tier"
  private_subnet_filter     = "private"

  ingress_cidrs = ["<allowed-cidr>"]
  ingress_ports = [443]
  egress_cidrs  = ["0.0.0.0/0"]
  egress_ports  = [0]

  additional_iam_policy_arns = []

  resource_tags = {
    Owner            = "<owner>"
    Environment      = "<environment>"
    Application      = "<application>"
    Name             = "<name>"
    ApplicationId    = "<application-id>"
    ManagedBy        = "Terraform"
  }
}
```

## Exemplo de Uso — EKS Auto Mode

```hcl
module "eks" {
  source = "./iac-terraform-aws-eks"

  cluster_name = "<cluster-name>"

  cluster = {
    version                   = "1.34"
    enabled_cluster_log_types = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
    endpoint_private_access   = true
    endpoint_public_access    = false
    service_ipv4_cidr         = "172.20.0.0/16"
  }

  auto_mode = {
    enabled    = true
    node_pools = ["general-purpose", "system"]
  }

  # Opcional: versão específica de add-on (apenas CoreDNS é instalado no Auto Mode)
  eks_addons = {
    COREDNS = {
      addon_name    = "coredns"
      addon_version = "<addon-version>" # ex: v1.11.4-eksbuild.2
    }
  }

  cluster_log_retention_in_days = 7

  vpc_filter_key            = "Name"
  vpc_filter                = "<vpc-name>"
  private_subnet_filter_key = "Tier"
  private_subnet_filter     = "private"

  ingress_cidrs = ["<allowed-cidr>"]
  ingress_ports = [443]
  egress_cidrs  = ["0.0.0.0/0"]
  egress_ports  = [0]

  additional_iam_policy_arns = []

  resource_tags = {
    Owner            = "<owner>"
    Environment      = "<environment>"
    Application      = "<application>"
    Name             = "<name>"
    ApplicationId    = "<application-id>"
    ManagedBy        = "Terraform"
  }
}
```

> **Versões disponíveis do CoreDNS:**
> ```bash
> aws eks describe-addon-versions \
>   --addon-name coredns \
>   --kubernetes-version <cluster-version> \
>   --query 'addons[].addonVersions[].addonVersion' \
>   --output table
> ```

---

## Conectando ao Cluster

O endpoint do cluster é **privado por padrão** (`endpoint_public_access = false`). O acesso à API só é possível dentro da VPC ou via conectividade privada.

### Pré-requisito: configurar o kubeconfig

```bash
aws eks update-kubeconfig \
  --name <cluster-name> \
  --region <aws-region>
```

### Opção 1 — AWS VPN Client (recomendado para ambientes corporativos)

Conecte na VPN da sua organização primeiro, depois execute o comando acima. O acesso já estará disponível pois o security group permite o CIDR da rede privada.

```bash
# Após conectar na VPN:
aws eks update-kubeconfig --name <cluster-name> --region <aws-region>
kubectl get nodes
```

### Opção 2 — SSM Port Forwarding via instância na VPC

Útil quando não há VPN disponível mas existe uma instância EC2 ou bastion na VPC com SSM habilitado.

```bash
aws ssm start-session \
  --target <instance-id> \
  --document-name AWS-StartPortForwardingSessionToRemoteHost \
  --parameters '{
    "host":["<cluster-endpoint>"],
    "portNumber":["443"],
    "localPortNumber":["8443"]
  }'
```

Com o túnel aberto, configure o kubeconfig apontando para `localhost:8443`.

### Opção 3 — Endpoint público (apenas para testes/debug)

> **Atenção:** não recomendado para produção.

Altere no `terraform.tfvars`:

```hcl
cluster = {
  # ...
  endpoint_public_access = true
}
```

Depois atualize o kubeconfig normalmente:

```bash
aws eks update-kubeconfig --name <cluster-name> --region <aws-region>
kubectl get nodes
```

---

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| [terraform](#requirement\_terraform) | >= 1.9.0 |
| [aws](#requirement\_aws) | ~> 6.47.0 |

## Providers

| Name | Version |
|------|---------|
| [aws](#provider\_aws) | ~> 6.47.0 |
| [tls](#provider\_tls) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_autoscaling_policy.eks](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/autoscaling_policy) | resource |
| [aws_autoscaling_policy.memory_autopolicy_down](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/autoscaling_policy) | resource |
| [aws_autoscaling_policy.memory_autopolicy_up](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/autoscaling_policy) | resource |
| [aws_cloudwatch_log_group.cluster](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_group) | resource |
| [aws_cloudwatch_metric_alarm.memory_utilization](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_eks_addon.asg_mode](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eks_addon) | resource |
| [aws_eks_addon.auto_mode](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eks_addon) | resource |
| [aws_eks_cluster.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eks_cluster) | resource |
| [aws_eks_node_group.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eks_node_group) | resource |
| [aws_iam_instance_profile.workers](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_instance_profile) | resource |
| [aws_iam_openid_connect_provider.oidc](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_openid_connect_provider) | resource |
| [aws_iam_role.auto_mode_nodes](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.cluster](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.workers](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy_attachment.additional_policies](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.auto_mode_nodes](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.cluster](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.workers](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_kms_key.eks](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |
| [aws_launch_template.nodes](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/launch_template) | resource |
| [aws_security_group.eks](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_iam_policy.AmazonEKSClusterPolicy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy) | data source |
| [aws_iam_policy.AmazonEKSVPCResourceController](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy) | data source |
| [aws_iam_policy.workers_AmazonEBSCSIDriverPolicy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy) | data source |
| [aws_iam_policy.workers_AmazonEC2ContainerRegistryReadOnly](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy) | data source |
| [aws_iam_policy.workers_AmazonEKSWorkerNodePolicy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy) | data source |
| [aws_iam_policy.workers_AmazonEKS_CNI_Policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy) | data source |
| [aws_iam_policy.workers_AmazonSSMManagedInstanceCore](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy) | data source |
| [aws_iam_policy.workers_CloudWatchAgentServerPolicy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy) | data source |
| [aws_iam_policy_document.auto_mode_nodes](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.cluster](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.workers](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_ssm_parameter.eks_ami_release_version](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ssm_parameter) | data source |
| [aws_subnets.private](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/subnets) | data source |
| [aws_vpc.eks_vpc](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/vpc) | data source |
| [tls_certificate.oidc](https://registry.terraform.io/providers/hashicorp/tls/latest/docs/data-sources/certificate) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| [additional\_iam\_policy\_arns](#input\_additional\_iam\_policy\_arns) | List of additional IAM policies ARNs for the Workers Node Instance Profile | `list(string)` | n/a | yes |
| [auto\_mode](#input\_auto\_mode) | Configuração do EKS Auto Mode. Quando enabled = true, node\_groups e scaling\_period não são necessários. Add-ons incompatíveis (vpc-cni, kube-proxy, aws-ebs-csi-driver) são removidos automaticamente. | `object({ enabled = bool, node_pools = optional(list(string), ["general-purpose", "system"]) })` | `{ enabled = false }` | no |
| [cluster](#input\_cluster) | Configuração do Cluster EKS | `object({ version = string, enabled_cluster_log_types = list(string), endpoint_private_access = bool, endpoint_public_access = bool, service_ipv4_cidr = string })` | n/a | yes |
| [cluster\_log\_retention\_in\_days](#input\_cluster\_log\_retention\_in\_days) | Tempo de vida dos logs definido em dias. | `number` | n/a | yes |
| [cluster\_name](#input\_cluster\_name) | Nome usado na criação dos recursos e do Launch Template | `string` | n/a | yes |
| [egress\_cidrs](#input\_egress\_cidrs) | Lista de blocos CIDRs permitidos no tráfego de saída. | `list(string)` | n/a | yes |
| [egress\_ports](#input\_egress\_ports) | Lista de portas de saída. | `list(number)` | n/a | yes |
| [eks\_addons](#input\_eks\_addons) | Mapa de EKS addons a serem instalados. No Auto Mode, CNI, KUBE-PROXY e CSI são filtrados automaticamente — apenas COREDNS é instalado. | `map(object({...}))` | CSI, CNI, kube-proxy, CoreDNS | no |
| [ingress\_cidrs](#input\_ingress\_cidrs) | Lista de blocos CIDR permitidos para entrada. Não aceita 0.0.0.0/0. | `list(string)` | n/a | yes |
| [ingress\_ports](#input\_ingress\_ports) | Lista de portas de entrada. | `list(number)` | n/a | yes |
| [node\_groups](#input\_node\_groups) | Mapa de configuração dos Node Groups. Obrigatório quando auto\_mode.enabled = false. | `map(object({...}))` | `{}` | no |
| [private\_subnet\_filter](#input\_private\_subnet\_filter) | Valor da tag para descoberta das subnets privadas. | `string` | n/a | yes |
| [private\_subnet\_filter\_key](#input\_private\_subnet\_filter\_key) | Chave da tag para descoberta das subnets privadas. | `string` | n/a | yes |
| [resource\_tags](#input\_resource\_tags) | Tags aplicadas a todos os recursos. Deve conter as chaves obrigatórias: Owner, Environment, Application, Name, ApplicationId, ManagedBy. | `map(string)` | (valores padrão) | no |
| [scaling\_period](#input\_scaling\_period) | Cooldown periods para políticas de scaling ASG (segundos, mín. 60). Obrigatório quando auto\_mode.enabled = false. | `set(number)` | `null` | no |
| [vpc\_filter](#input\_vpc\_filter) | Valor da tag para descoberta da VPC. | `string` | n/a | yes |
| [vpc\_filter\_key](#input\_vpc\_filter\_key) | Chave da tag para descoberta da VPC. | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| [auto\_mode\_node\_role\_arn](#output\_auto\_mode\_node\_role\_arn) | ARN da role IAM dos nodes do EKS Auto Mode. Null quando auto\_mode.enabled = false. |
| [cluster\_arn](#output\_cluster\_arn) | EKS Cluster ARN |
| [cluster\_certificate\_authority](#output\_cluster\_certificate\_authority) | Cluster Certificate Authority |
| [cluster\_endpoint](#output\_cluster\_endpoint) | Endpoint da API do cluster Kubernetes. |
| [cluster\_name](#output\_cluster\_name) | Nome do cluster Kubernetes. |
| [eks\_addons](#output\_eks\_addons) | Installed EKS addons |
| [node\_group\_asg\_names](#output\_node\_group\_asg\_names) | Map of node group keys to Auto Scaling Group names |
| [node\_group\_ids](#output\_node\_group\_ids) | Map of EKS node group IDs keyed by node group name |
| [node\_groups](#output\_node\_groups) | Full EKS node group objects |
| [node\_instance\_profile](#output\_node\_instance\_profile) | Node Instance Profile |
| [node\_role\_arn](#output\_node\_role\_arn) | Node Role ARN |
| [node\_role\_name](#output\_node\_role\_name) | Node Role name |
| [oidc\_provider\_arn](#output\_oidc\_provider\_arn) | OIDC Provider ARN |
| [oidc\_provider\_url](#output\_oidc\_provider\_url) | OIDC Provider URL |
| [private\_subnets\_ids](#output\_private\_subnets\_ids) | IDs das Subnets Privadas |
| [security\_group\_id](#output\_security\_group\_id) | Security Group ID |
| [vpc\_id](#output\_vpc\_id) | ID da VPC |
<!-- END_TF_DOCS -->
