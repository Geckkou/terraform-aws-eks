/*
Encriptação das Secrets: Quando você cria uma "secret" no Kubernetes, os dados dentro dela são automaticamente criptografados usando a chave KMS especificada antes de serem armazenados etcd, o banco de dados de configuração do Kubernetes.

Descriptografia: Quando um pod necessita acessar uma "secret", o EKS se comunica com o KMS para descriptografar os dados da "secret". O KMS usa a chave mestra correspondente para descriptografar a "secret" e a retorna para o EKS, que por sua vez a disponibiliza para o pod.

REF: https://kubernetes.io/docs/tasks/administer-cluster/encrypt-data/
https://docs.aws.amazon.com/eks/latest/userguide/enable-kms.html
*/

resource "aws_kms_key" "eks" {
  description             = "KMS key for secret encryption"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  policy                  = <<POLICY
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "Enable IAM User Permissions",
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
      },
      "Action": "kms:*",
      "Resource": "*"
    }
  ]
}
POLICY
}