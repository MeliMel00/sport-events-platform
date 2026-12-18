# Ce que le Pipe et les cibles de la règle n'ont pas réussi à livrer
resource "aws_sqs_queue" "events_dlq" {
  name                      = "sport-events-platform-events-dlq"
  sqs_managed_sse_enabled   = true
  message_retention_seconds = 1209600 # 14 jours, le maximum
}

data "aws_iam_policy_document" "events_dlq" {
  statement {
    actions   = ["sqs:SendMessage"]            # la même action que celle du Pipe
    resources = [aws_sqs_queue.events_dlq.arn] # l'ARN de la DLQ

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"] # comme dans la politique du topic
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [aws_cloudwatch_event_rule.activity_recorded.arn] # le nom de la règle (notification.tf)
    }
  }
}

resource "aws_sqs_queue_policy" "events_dlq" {
  queue_url = aws_sqs_queue.events_dlq.url
  policy    = data.aws_iam_policy_document.events_dlq.json
}