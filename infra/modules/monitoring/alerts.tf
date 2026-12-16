resource "aws_sns_topic" "alerts" {
  name = "training-events-alerts" # training-events-…
}

resource "aws_sns_topic_subscription" "alerts_email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"                # comment veut-on être prévenu ?
  endpoint  = var.notification_email # l'adresse
}