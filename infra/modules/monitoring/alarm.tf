resource "aws_cloudwatch_metric_alarm" "events_dlq" {
  alarm_name          = "training-events-events-dlq-not-empty"
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = var.events_dlq_name } # l'entrée du module
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0                          # « au moins 1 message » = plus grand que… ?
  alarm_actions       = [aws_sns_topic.alerts.arn] # où envoyer l'alerte ? (le topic de alerts.tf)
  treat_missing_data  = "notBreaching"
}