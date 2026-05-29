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
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.47.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | ~> 6.47.0 |
| <a name="provider_tls"></a> [tls](#provider\_tls) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_autoscaling_policy.eks](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/autoscaling_policy) | resource |
| [aws_autoscaling_policy.memory_autopolicy_down](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/autoscaling_policy) | resource |
| [aws_autoscaling_policy.memory_autopolicy_up](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/autoscaling_policy) | resource |
| [aws_cloudwatch_log_group.cluster](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_group) | resource |
| [aws_cloudwatch_metric_alarm.memory_utilization](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_eks_access_entry.admins](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eks_access_entry) | resource |
| [aws_eks_access_policy_association.admins](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eks_access_policy_association) | resource |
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
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_additional_iam_policy_arns"></a> [additional\_iam\_policy\_arns](#input\_additional\_iam\_policy\_arns) | List of addicional IAM policies ARNs for the Workers Node Instance Profile | `list(string)` | n/a | yes |
| <a name="input_auto_mode"></a> [auto\_mode](#input\_auto\_mode) | Configuração do EKS Auto Mode. Quando enabled = true, o AWS gerencia o compute automaticamente — node\_groups e scaling\_period não são necessários. | <pre>object({<br/>    enabled    = bool<br/>    node_pools = optional(list(string), ["general-purpose", "system"])<br/>  })</pre> | <pre>{<br/>  "enabled": false<br/>}</pre> | no |
| <a name="input_cluster"></a> [cluster](#input\_cluster) | Mapa de configuração do Cluster | <pre>object({<br/>    version                   = string<br/>    enabled_cluster_log_types = list(string)<br/>    endpoint_private_access   = bool<br/>    endpoint_public_access    = bool<br/>    service_ipv4_cidr         = string<br/>  })</pre> | n/a | yes |
| <a name="input_cluster_admins"></a> [cluster\_admins](#input\_cluster\_admins) | Lista de ARNs IAM (usuários ou roles) que receberão acesso de administrador ao cluster via EKS Access Entry. | `list(string)` | `[]` | no |
| <a name="input_cluster_log_retention_in_days"></a> [cluster\_log\_retention\_in\_days](#input\_cluster\_log\_retention\_in\_days) | Tempo de vida dos logs definido em dias. | `number` | n/a | yes |
| <a name="input_cluster_name"></a> [cluster\_name](#input\_cluster\_name) | Nome que será usado na criação de alguns recursos e do Launch Template | `string` | n/a | yes |
| <a name="input_egress_cidrs"></a> [egress\_cidrs](#input\_egress\_cidrs) | Lista de blocos CIDRs permitidos no tráfego de saída. | `list(string)` | n/a | yes |
| <a name="input_egress_ports"></a> [egress\_ports](#input\_egress\_ports) | Lista de portas de saida personalizadas que podem acessar o endpoint do servidor. | `list(number)` | n/a | yes |
| <a name="input_eks_addons"></a> [eks\_addons](#input\_eks\_addons) | Mapa de EKS addons a serem instalados no cluster | <pre>map(object({<br/>    addon_name               = string<br/>    addon_version            = optional(string)<br/>    configuration_values     = optional(string)<br/>    service_account_role_arn = optional(string)<br/>    resolve_conflicts        = optional(string, "OVERWRITE")<br/>  }))</pre> | <pre>{<br/>  "CNI": {<br/>    "addon_name": "vpc-cni"<br/>  },<br/>  "COREDNS": {<br/>    "addon_name": "coredns"<br/>  },<br/>  "CSI": {<br/>    "addon_name": "aws-ebs-csi-driver"<br/>  },<br/>  "KUBE-PROXY": {<br/>    "addon_name": "kube-proxy"<br/>  }<br/>}</pre> | no |
| <a name="input_ingress_cidrs"></a> [ingress\_cidrs](#input\_ingress\_cidrs) | Lista de blocos CIDR permitidos para o endpoint do servidor. | `list(string)` | n/a | yes |
| <a name="input_ingress_ports"></a> [ingress\_ports](#input\_ingress\_ports) | Lista de portas de entrada personalizadas que podem acessar o endpoint do servidor. | `list(number)` | n/a | yes |
| <a name="input_node_groups"></a> [node\_groups](#input\_node\_groups) | Mapa de configuração do NodeGroup. Obrigatório quando auto\_mode.enabled = false. | <pre>map(object({<br/>    desired_size   = number<br/>    min_size       = number<br/>    max_size       = number<br/>    labels         = map(string)<br/>    capacity_type  = string<br/>    ami_id         = optional(string)<br/>    instance_types = list(string)<br/>    device_name    = string<br/>    volume_type    = string<br/>    volume_size    = number<br/>  }))</pre> | `{}` | no |
| <a name="input_private_subnet_filter"></a> [private\_subnet\_filter](#input\_private\_subnet\_filter) | Valor de tag Subnet para achar a Subnet através de um Data com valor de tag. | `string` | n/a | yes |
| <a name="input_private_subnet_filter_key"></a> [private\_subnet\_filter\_key](#input\_private\_subnet\_filter\_key) | Subnet tag:(value) Valor para achar uma Subnet através de um Data com chave de tag. | `string` | n/a | yes |
| <a name="input_resource_tags"></a> [resource\_tags](#input\_resource\_tags) | Tags to set for all resources | `map(string)` | <pre>{<br/>  "Application": "EKS",<br/>  "ApplicationId": "NA",<br/>  "Environment": "NoProd",<br/>  "ManagedBy": "Terraform",<br/>  "Name": "EKS-Module",<br/>  "Owner": "User"<br/>}</pre> | no |
| <a name="input_scaling_period"></a> [scaling\_period](#input\_scaling\_period) | Cooldown periods for ASG scaling policies (seconds). Obrigatório quando auto\_mode.enabled = false. | `set(number)` | `null` | no |
| <a name="input_vpc_filter"></a> [vpc\_filter](#input\_vpc\_filter) | Valor de tag VPC para achar a VPC através de um Data com valor de tag. | `string` | n/a | yes |
| <a name="input_vpc_filter_key"></a> [vpc\_filter\_key](#input\_vpc\_filter\_key) | VPC tag:(value) Valor para achar uma VPC através de um Data com chave de tag. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_auto_mode_node_role_arn"></a> [auto\_mode\_node\_role\_arn](#output\_auto\_mode\_node\_role\_arn) | ARN da role IAM dos nodes do EKS Auto Mode. Null quando auto\_mode.enabled = false. |
| <a name="output_cluster_arn"></a> [cluster\_arn](#output\_cluster\_arn) | EKS Cluster ARN |
| <a name="output_cluster_certificate_authority"></a> [cluster\_certificate\_authority](#output\_cluster\_certificate\_authority) | Cluster Certificate Authority |
| <a name="output_cluster_endpoint"></a> [cluster\_endpoint](#output\_cluster\_endpoint) | Endpoint da API do cluster Kubernetes. |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | Nome do cluster Kubernetes. |
| <a name="output_eks_addons"></a> [eks\_addons](#output\_eks\_addons) | Installed EKS addons |
| <a name="output_node_group_asg_names"></a> [node\_group\_asg\_names](#output\_node\_group\_asg\_names) | Map of node group keys to Auto Scaling Group names |
| <a name="output_node_group_ids"></a> [node\_group\_ids](#output\_node\_group\_ids) | Map of EKS node group IDs keyed by node group name |
| <a name="output_node_groups"></a> [node\_groups](#output\_node\_groups) | Full EKS node group objects |
| <a name="output_node_instance_profile"></a> [node\_instance\_profile](#output\_node\_instance\_profile) | Node Instance Profile |
| <a name="output_node_role_arn"></a> [node\_role\_arn](#output\_node\_role\_arn) | Node Role ARN |
| <a name="output_node_role_name"></a> [node\_role\_name](#output\_node\_role\_name) | Node Role name |
| <a name="output_oidc_provider_arn"></a> [oidc\_provider\_arn](#output\_oidc\_provider\_arn) | OIDC Provider ARN |
| <a name="output_oidc_provider_url"></a> [oidc\_provider\_url](#output\_oidc\_provider\_url) | OIDC Provider URL |
| <a name="output_private_subnets_ids"></a> [private\_subnets\_ids](#output\_private\_subnets\_ids) | IDs das Subnets Privadas |
| <a name="output_security_group_id"></a> [security\_group\_id](#output\_security\_group\_id) | Security Group ID |
| <a name="output_vpc_id"></a> [vpc\_id](#output\_vpc\_id) | ID da VPC |
<!-- END_TF_DOCS -->
