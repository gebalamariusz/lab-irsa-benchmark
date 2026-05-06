output "trust_anchor_arn" {
  description = "Trust Anchor ARN (do --trust-anchor-arn w aws_signing_helper)"
  value       = aws_rolesanywhere_trust_anchor.lab_ca.arn
}

output "profile_arn" {
  description = "Profile ARN (do --profile-arn w aws_signing_helper)"
  value       = aws_rolesanywhere_profile.lab_pod.arn
}

output "role_arn" {
  description = "Role ARN (do --role-arn w aws_signing_helper)"
  value       = aws_iam_role.ra_pod.arn
}

output "ca_cert_path" {
  description = "Path do CA cert (lokalnie)"
  value       = var.ca_cert_path
}
