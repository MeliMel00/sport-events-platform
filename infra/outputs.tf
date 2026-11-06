output "activities_queue_url" {
  value = aws_sqs_queue.activities.url
}

output "activities_dlq_url" {
  value = aws_sqs_queue.activities_dlq.url
}