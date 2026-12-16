data "aws_caller_identity" "current" {}

# Qui a le droit d'utiliser le rôle : le service Pipes
data "aws_iam_policy_document" "pipe_assume" {
  statement {
    actions = ["sts:AssumeRole"] # la même action que pour la Lambda

    principals {
      type        = "Service"
      identifiers = ["pipes.amazonaws.com"]
    }

    # Seulement quand Pipes agit pour MON compte (confused deputy)
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "pipe" {
  name               = "training-events-pipe"
  assume_role_policy = data.aws_iam_policy_document.pipe_assume.json
}

# Ce que le Pipe a le droit de faire
data "aws_iam_policy_document" "pipe" {
  statement {
    actions   = ["dynamodb:DescribeStream", "dynamodb:GetShardIterator", "dynamodb:GetRecords", "dynamodb:ListStreams"] # les 4 actions DynamoDB, entre guillemets, séparées par des virgules
    resources = [var.stream_arn]                                                                                        # l'entrée du module qui contient l'ARN du stream
  }

  statement {
    actions   = ["events:PutEvents"]
    resources = [aws_cloudwatch_event_bus.training.arn]
  }

  statement {
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.events_dlq.arn] # la DLQ du module, voir dlq.tf
  }
}

resource "aws_iam_role_policy" "pipe" {
  name   = "pipe"
  role   = aws_iam_role.pipe.id
  policy = data.aws_iam_policy_document.pipe.json
}

resource "aws_pipes_pipe" "activities" {
  name     = "training-events-activities"
  role_arn = aws_iam_role.pipe.arn                 # le rôle que tu viens d'écrire
  source   = var.stream_arn                        # d'où viennent les événements ?
  target   = aws_cloudwatch_event_bus.training.arn # où vont-ils ?

  source_parameters {
    dynamodb_stream_parameters {
      starting_position      = "TRIM_HORIZON" # "LATEST" ou "TRIM_HORIZON" ?
      batch_size             = 1
      maximum_retry_attempts = 3

      dead_letter_config {
        arn = aws_sqs_queue.events_dlq.arn # le même ARN que dans ton statement
      }
    }

    filter_criteria {
      filter {
        pattern = jsonencode({
          eventName = ["INSERT"] # condition 1 : quel type d'écriture ?
          dynamodb = {
            Keys = {
              id = {
                S = [{ "anything-but" = { prefix = "stats#" } }] # condition 2 : tout SAUF…
              }
            }
          }
        })
      }
    }
  }

  target_parameters {
    eventbridge_event_bus_parameters {
      source      = "training-events.processing" # dans les décisions du M3
      detail_type = "ActivityRecorded"           # idem
    }
  }

  depends_on = [aws_iam_role_policy.pipe]
}