# Ce que l'étape ingestion expose aux autres étapes et à la racine

output "queue_arn" {
  description = "File des activités : l'étape processing la lit"
  value       = aws_sqs_queue.activities.arn
}

output "queue_url" {
  value = aws_sqs_queue.activities.url
}

output "dlq_url" {
  value = aws_sqs_queue.activities_dlq.url
}

output "api_url" {
  value = aws_apigatewayv2_stage.default.invoke_url
}

output "imports_bucket" {
  value = aws_s3_bucket.imports.bucket
}

output "dlq_name" {
  description = "DLQ de la file des activités : surveillée par monitoring"
  value       = aws_sqs_queue.activities_dlq.name
}

output "import_failures_name" {
  description = "Événements S3 qu'import_csv n'a pas réussi à traiter : surveillée par monitoring"
  value       = aws_sqs_queue.import_failures.name
}
