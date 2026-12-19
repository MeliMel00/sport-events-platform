output "dlq_name" {
  value = aws_sqs_queue.events_dlq.name # l'alarme veut le NOM de la file
}
output "pipe_name" {
  value = aws_pipes_pipe.activities.name
}

output "state_machine_arn" {
  value = aws_sfn_state_machine.weekly_stats.arn
}

output "summary_state_machine_arn" {
  value = aws_sfn_state_machine.weekly_summary.arn
}
