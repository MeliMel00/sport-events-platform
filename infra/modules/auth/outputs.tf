data "aws_region" "current" {}

output "user_pool_id" {
  value = aws_cognito_user_pool.users.id
}

output "client_id" {
  description = "Identifiant de l'app client : c'est l'audience des jetons, vérifiée par l'API"
  value       = aws_cognito_user_pool_client.front.id
}

output "issuer" {
  description = "Émetteur des jetons : l'API vérifie que le jeton vient bien de CE user pool"
  value       = "https://${aws_cognito_user_pool.users.endpoint}"
}

output "login_domain" {
  value = "https://${aws_cognito_user_pool_domain.login.domain}.auth.${data.aws_region.current.region}.amazoncognito.com"
}
