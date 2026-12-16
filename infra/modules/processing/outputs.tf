# Ce que l'étape processing expose (l'étape events en aura besoin au M3)

output "table_name" {
  value = aws_dynamodb_table.activities.name
}

output "table_arn" {
  value = aws_dynamodb_table.activities.arn
}

output "stream_arn" {
  value = aws_dynamodb_table.activities.stream_arn
}
output "function_name" {
  description = "Lambda process_activity : surveillée par monitoring"
  value       = module.process_activity.function_name
}
