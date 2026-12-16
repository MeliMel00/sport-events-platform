resource "aws_sns_topic" "activities" {
  name = "training-events-activities"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.activities.arn
  protocol  = "email"                # comment veut-on être prévenu ?
  endpoint  = var.notification_email # l'adresse
}

# La règle : capter les ActivityRecorded sur NOTRE bus
resource "aws_cloudwatch_event_rule" "activity_recorded" {
  name           = "training-events-activity-recorded"
  event_bus_name = aws_cloudwatch_event_bus.training.name # ⚠️ ici on veut le NOM du bus, pas l'ARN

  event_pattern = jsonencode({
    source        = ["training-events.processing"] # la source écrite dans le Pipe
    "detail-type" = ["ActivityRecorded"]           # le detail_type écrit dans le Pipe
  })
}

# La cible : envoyer ce que la règle capte vers le topic
resource "aws_cloudwatch_event_target" "email" {
  rule           = aws_cloudwatch_event_rule.activity_recorded.name
  event_bus_name = aws_cloudwatch_event_bus.training.name # pareil : le NOM
  arn            = aws_sns_topic.activities.arn

  retry_policy {
    maximum_retry_attempts       = 3    # ton choix, comme pour le Pipe
    maximum_event_age_in_seconds = 3600 # abandonner après 1 h au lieu de 24 h
  }

  dead_letter_config {
    arn = aws_sqs_queue.events_dlq.arn
  }

  # N'envoyer que l'utile, au lieu de tout l'événement en JSON brut
  input_transformer {
    input_paths = {
      sport = "$.detail.dynamodb.NewImage.sport.S" # .S : déballer la valeur de son type DynamoDB
      date  = "$.detail.dynamodb.NewImage.date.S"
      id    = "$.detail.dynamodb.NewImage.id.S"
    }
    # SNS attend une chaîne JSON, d'où les guillemets échappés
    input_template = "\"Nouvelle activité : <sport> le <date> (id <id>)\""
  }

}

# La politique du topic : « j'accepte qu'EventBridge publie chez moi »
data "aws_iam_policy_document" "topic" {
  statement {
    actions   = ["sns:Publish"] # publier sur SNS : sns:…
    resources = [aws_sns_topic.activities.arn]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"] # le service EventBridge : <nom court>.amazonaws.com
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [aws_cloudwatch_event_rule.activity_recorded.arn] # seulement notre règle (confused deputy)
    }
  }
}

resource "aws_sns_topic_policy" "activities" {
  arn    = aws_sns_topic.activities.arn
  policy = data.aws_iam_policy_document.topic.json

}