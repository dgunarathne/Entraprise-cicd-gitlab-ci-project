output "cluster_name" {
  description = "EKS cluster name."
  value       = aws_eks_cluster.this.name
}

output "cluster_endpoint" {
  description = "EKS API server endpoint."
  value       = aws_eks_cluster.this.endpoint
}

output "cluster_certificate_authority_data" {
  description = "Base64-encoded cluster CA certificate, for kubeconfig generation."
  value       = aws_eks_cluster.this.certificate_authority[0].data
}

output "cluster_security_group_id" {
  description = "Security group ID EKS assigns to the control plane ENIs."
  value       = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
}

output "oidc_provider_arn" {
  description = "ARN of this cluster's IAM OIDC provider — feed into terraform/modules/iam-irsa as oidc_provider_arn."
  value       = aws_iam_openid_connect_provider.eks.arn
}

output "oidc_provider_url" {
  description = "Issuer URL of this cluster's IAM OIDC provider, without the https:// prefix — feed into terraform/modules/iam-irsa as oidc_provider_url."
  value       = replace(aws_iam_openid_connect_provider.eks.url, "https://", "")
}

output "node_role_arn" {
  description = "IAM role ARN shared by all managed node groups (needed for the aws-auth ConfigMap / access entries granting nodes cluster access)."
  value       = aws_iam_role.node.arn
}

output "kms_key_arn" {
  description = "ARN of the KMS key used for EKS secrets envelope encryption."
  value       = aws_kms_key.eks.arn
}
