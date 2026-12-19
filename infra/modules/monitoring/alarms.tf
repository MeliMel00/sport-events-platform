resource "aws_cloudwatch_metric_alarm" "events_dlq" {
  alarm_name          = "sport-events-platform-events-dlq-not-empty"
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = var.events_dlq_name } # l'entrée du module
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0                          # alerte dès le premier message
  alarm_actions       = [aws_sns_topic.alerts.arn] # où envoyer l'alerte ? (le topic de alerts.tf)
  treat_missing_data  = "notBreaching"
}
# Même principe que la DLQ d'events : un message en DLQ n'est jamais normal
resource "aws_cloudwatch_metric_alarm" "ingestion_dlq" {
  alarm_name          = "sport-events-platform-ingestion-dlq-not-empty"
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = var.ingestion_dlq_name }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  alarm_actions       = [aws_sns_topic.alerts.arn]
  treat_missing_data  = "notBreaching"
}

# Un CSV dont l'import a échoué 3 fois (1 + 2 nouveaux essais) : à corriger puis redéposer
resource "aws_cloudwatch_metric_alarm" "import_failures" {
  alarm_name          = "sport-events-platform-import-failures-not-empty"
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = var.import_failures_name }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  alarm_actions       = [aws_sns_topic.alerts.arn]
  treat_missing_data  = "notBreaching"
}

# La Lambda plante (exception non attrapée, timeout).
# Un message invalide ne compte PAS ici : il est signalé dans batchItemFailures,
# l'invocation réussit. Celui-là, c'est l'alarme ingestion_dlq qui le verra.
resource "aws_cloudwatch_metric_alarm" "process_errors" {
  alarm_name          = "sport-events-platform-process-activity-errors"
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = var.process_function_name }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  alarm_actions       = [aws_sns_topic.alerts.arn]
  treat_missing_data  = "notBreaching"
}

# Le Pipe n'arrive pas à publier sur le bus
resource "aws_cloudwatch_metric_alarm" "pipe_failed" {
  alarm_name          = "sport-events-platform-pipe-failed"
  namespace           = "AWS/EventBridge/Pipes"
  metric_name         = "ExecutionFailed"
  dimensions          = { PipeName = var.pipe_name }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  alarm_actions       = [aws_sns_topic.alerts.arn]
  treat_missing_data  = "notBreaching"
}

resource "aws_cloudwatch_metric_alarm" "sfn_failed" {
  alarm_name          = "sport-events-platform-weekly-stats-failed"
  namespace           = "AWS/States"
  metric_name         = "ExecutionsFailed"
  dimensions          = { StateMachineArn = var.state_machine_arn }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  alarm_actions       = [aws_sns_topic.alerts.arn]
  treat_missing_data  = "notBreaching"
}

# Le résumé du lundi a échoué
resource "aws_cloudwatch_metric_alarm" "summary_failed" {
  alarm_name          = "sport-events-platform-weekly-summary-failed"
  namespace           = "AWS/States"
  metric_name         = "ExecutionsFailed"
  dimensions          = { StateMachineArn = var.summary_state_machine_arn }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  alarm_actions       = [aws_sns_topic.alerts.arn]
  treat_missing_data  = "notBreaching"
}
