output "api_url" {
  value = module.ingestion.api_url
}

output "activities_queue_url" {
  value = module.ingestion.queue_url
}

output "activities_dlq_url" {
  value = module.ingestion.dlq_url
}

output "imports_bucket" {
  value = module.ingestion.imports_bucket
}

output "activities_table" {
  value = module.processing.table_name
}

output "front_url" {
  value = module.frontend.url
}

output "front_bucket" {
  value = module.frontend.bucket_name
}

output "front_distribution_id" {
  value = module.frontend.distribution_id
}

# Configuration lue par Angular au démarrage (déposée en config.json à côté du site)
output "front_config" {
  value = {
    apiUrl      = module.ingestion.api_url
    authority   = module.auth.issuer
    clientId    = module.auth.client_id
    loginDomain = module.auth.login_domain
  }
}

output "user_pool_id" {
  value = module.auth.user_pool_id
}

output "stats_api_url" {
  value = module.container.url
}

output "ecr_repository_url" {
  value = module.container.ecr_repository_url
}
