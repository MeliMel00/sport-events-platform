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
