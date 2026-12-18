resource "aws_sns_topic" "alerts" {
  name = "sport-events-platform-alerts" # sport-events-platform-…
}

resource "aws_sns_topic_subscription" "alerts_email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.notification_email # l'adresse
}