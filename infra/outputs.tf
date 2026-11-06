output "activities_queue_url" {
  value = aws_sqs_queue.activities.url
}

output "activities_dlq_url" {
  value = aws_sqs_queue.activities_dlq.url
}

output "api_url" {
  value = aws_apigatewayv2_stage.default.invoke_url
}

output "imports_bucket" {
  value = aws_s3_bucket.imports.bucket
}