# La file des activités et sa DLQ, partagées par les deux ingestions

# La file des messages à problème
resource "aws_sqs_queue" "activities_dlq" {
  name                      = "training-events-activities-dlq"
  message_retention_seconds = 1209600 # 14 jours, le maximum
}

# La file principale
resource "aws_sqs_queue" "activities" {
  name                       = "training-events-activities"
  visibility_timeout_seconds = 60

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.activities_dlq.arn
    maxReceiveCount     = 3
  })
}