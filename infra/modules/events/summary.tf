# Le résumé hebdomadaire : lire les compteurs de la semaine passée, rédiger un texte, l'envoyer par email
resource "aws_cloudwatch_log_group" "summary" {
  name              = "/aws/vendedlogs/states/sport-events-platform-weekly-summary"
  retention_in_days = 7
}

resource "aws_sfn_state_machine" "weekly_summary" {
  name     = "sport-events-platform-weekly-summary"
  type     = "STANDARD"
  role_arn = aws_iam_role.summary.arn

  # À la création, AWS vérifie que le rôle peut écrire les logs : la politique doit exister avant
  depends_on = [aws_iam_role_policy.summary]

  tracing_configuration {
    enabled = true
  }

  logging_configuration {
    log_destination        = "${aws_cloudwatch_log_group.summary.arn}:*"
    include_execution_data = true
    level                  = "ERROR"
  }

  definition = jsonencode({
    QueryLanguage = "JSONata"
    StartAt       = "ComputeWeek"
    States = {
      # Étape 1 : la semaine ISO d'il y a 7 jours (604 800 000 ms), ex. 2026-W51
      ComputeWeek = {
        Type = "Pass"
        Assign = {
          week = "{% $fromMillis($toMillis($now()) - 604800000, '[X0001]-W[W01]') %}"
        }
        Next = "ReadStats"
      }

      # Étape 2 : les compteurs de la semaine. Scan, car la table n'a pas de clé de tri
      ReadStats = {
        Type     = "Task"
        Resource = "arn:aws:states:::aws-sdk:dynamodb:scan"
        Arguments = {
          TableName                = var.table_name
          FilterExpression         = "begins_with(id, :prefix)"
          ProjectionExpression     = "id, #count"
          ExpressionAttributeNames = { "#count" = "count" }
          ExpressionAttributeValues = {
            ":prefix" = { S = "{% 'stats#' & $week & '#' %}" }
          }
        }
        Assign = { stats = "{% $states.result.Items %}" }
        Next   = "HasActivities"
      }

      # Étape 3 : aucune activité, on s'arrête sans appeler l'IA
      HasActivities = {
        Type = "Choice"
        Choices = [{
          Condition = "{% $count($stats) >= 1 %}"
          Next      = "GenerateSummary"
        }]
        Default = "NoActivity"
      }

      NoActivity = { Type = "Succeed" }

      # Étape 4 : Bedrock rédige le résumé, appelé directement, sans Lambda
      GenerateSummary = {
        Type     = "Task"
        Resource = "arn:aws:states:::aws-sdk:bedrockruntime:converse"
        Arguments = {
          ModelId = "eu.anthropic.claude-haiku-5-5"
          Messages = [{
            Role = "user"
            Content = [{
              Text = "{% 'Tu es un coach sportif. Écris en français un résumé de 3 ou 4 phrases, sur un ton encourageant, en texte simple. Utilise seulement les chiffres fournis : count est le nombre de séances par sport. Voici les chiffres de la semaine ' & $week & ' : ' & $string($stats) %}"
            }]
          }]
          InferenceConfig = { MaxTokens = 300 }
        }
        Retry = [{
          ErrorEquals     = ["BedrockRuntime.ThrottlingException", "BedrockRuntime.ServiceUnavailableException", "BedrockRuntime.InternalServerException"] # erreurs passagères uniquement
          IntervalSeconds = 5
          MaxAttempts     = 3
          BackoffRate     = 2
        }]
        Assign = {
          summary    = "{% $states.result.Output.Message.Content[0].Text %}"
          stopReason = "{% $states.result.StopReason %}"
        }
        Next = "IsSummaryComplete"
      }

      # Le texte est-il complet ? Un texte coupé n'est pas une erreur pour Bedrock
      IsSummaryComplete = {
        Type = "Choice"
        Choices = [{
          Condition = "{% $stopReason = 'end_turn' %}"
          Next      = "SendEmail"
        }]
        Default = "SummaryIncomplete"
      }

      SummaryIncomplete = {
        Type  = "Fail"
        Error = "SummaryIncomplete"
        Cause = "{% 'Bedrock stopped with: ' & $stopReason %}"
      }

      # Étape 5 : l'email, par le topic des activités
      SendEmail = {
        Type     = "Task"
        Resource = "arn:aws:states:::sns:publish"
        Arguments = {
          TopicArn = aws_sns_topic.activities.arn
          Subject  = "Ton resume de la semaine" # SNS n'accepte que l'ASCII dans l'objet
          Message  = "{% $summary %}"
        }
        End = true
      }
    }
  })
}

# ── Rôle de la Step Function : lire les compteurs, publier le résumé ──
resource "aws_iam_role" "summary" {
  name               = "sport-events-platform-weekly-summary"
  assume_role_policy = data.aws_iam_policy_document.stats_assume.json # même confiance que weekly_stats
}

data "aws_iam_policy_document" "summary" {
  statement {
    actions   = ["dynamodb:Scan"]
    resources = [var.table_arn]
  }
  statement {
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.activities.arn]
  }
  statement {
    # Le profil répartit les appels entre plusieurs régions d'Europe : il faut le droit sur le profil et sur le modèle
    actions = ["bedrock:InvokeModel"]
    resources = [
      "arn:aws:bedrock:eu-west-3:${data.aws_caller_identity.current.account_id}:inference-profile/eu.anthropic.claude-haiku-5-5",
      "arn:aws:bedrock:*::foundation-model/anthropic.claude-haiku-5-5",
    ]
  }
  statement {
    actions   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords", "xray:GetSamplingRules", "xray:GetSamplingTargets"]
    resources = ["*"]
  }
  statement {
    # Livraison des logs par Step Functions : AWS n'accepte pas d'ARN précis pour ces actions
    actions = [
      "logs:CreateLogDelivery", "logs:GetLogDelivery", "logs:UpdateLogDelivery",
      "logs:DeleteLogDelivery", "logs:ListLogDeliveries",
      "logs:PutResourcePolicy", "logs:DescribeResourcePolicies", "logs:DescribeLogGroups",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "summary" {
  name   = "summary"
  role   = aws_iam_role.summary.id
  policy = data.aws_iam_policy_document.summary.json
}

# ── Le réveil : tous les lundis à 8 h, heure de Paris ──
resource "aws_scheduler_schedule" "weekly_summary" {
  name                         = "sport-events-platform-weekly-summary"
  schedule_expression          = "cron(0 8 ? * MON *)"
  schedule_expression_timezone = "Europe/Paris" # suit l'heure d'été et d'hiver

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_sfn_state_machine.weekly_summary.arn
    role_arn = aws_iam_role.schedule_to_summary.arn

    retry_policy {
      maximum_retry_attempts       = 3
      maximum_event_age_in_seconds = 3600
    }

    dead_letter_config {
      arn = aws_sqs_queue.events_dlq.arn
    }
  }
}

data "aws_iam_policy_document" "schedule_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "schedule_to_summary" {
  name               = "sport-events-platform-schedule-to-summary"
  assume_role_policy = data.aws_iam_policy_document.schedule_assume.json
}

data "aws_iam_policy_document" "schedule_to_summary" {
  statement {
    actions   = ["states:StartExecution"]
    resources = [aws_sfn_state_machine.weekly_summary.arn]
  }
  statement {
    # Scheduler dépose lui-même dans la DLQ, avec ce rôle
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.events_dlq.arn]
  }
}

resource "aws_iam_role_policy" "schedule_to_summary" {
  name   = "schedule-to-summary"
  role   = aws_iam_role.schedule_to_summary.id
  policy = data.aws_iam_policy_document.schedule_to_summary.json
}
