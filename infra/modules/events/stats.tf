# L'historique des exécutions en échec (le préfixe vendedlogs évite une politique de ressource)
resource "aws_cloudwatch_log_group" "stats" {
  name              = "/aws/vendedlogs/states/training-events-weekly-stats"
  retention_in_days = 7
}

resource "aws_sfn_state_machine" "weekly_stats" {
  name     = "training-events-weekly-stats"
  type     = "STANDARD"             # ① STANDARD ou EXPRESS ? (décisions du M3)
  role_arn = aws_iam_role.stats.arn # le rôle, écrit en 4c

  # À la création, AWS vérifie que le rôle peut écrire les logs : la politique doit exister avant
  depends_on = [aws_iam_role_policy.stats]

  tracing_configuration {
    enabled = true
  }

  logging_configuration {
    log_destination        = "${aws_cloudwatch_log_group.stats.arn}:*" # le :* est imposé par AWS
    include_execution_data = true                                      # données de l'activité, aucun secret
    level                  = "ERROR"                                   # les échecs seulement : les réussites ne coûtent rien
  }

  definition = jsonencode({
    QueryLanguage = "JSONata"
    StartAt       = "Preparer"
    States = {
      # Étape 1 : extraire l'activité et calculer la semaine ISO (ex. 2026-W47)
      Preparer = {
        Type = "Pass"
        Assign = {
          activity = "{% $states.input.detail.dynamodb.NewImage %}"
          week     = "{% $fromMillis($toMillis($states.input.detail.dynamodb.NewImage.date.S), '[X0001]-W[W01]') %}"
        }
        Next = "Compter"
      }

      # Étape 2 : +1 au compteur, seulement si l'activité n'a pas déjà été comptée
      Compter = {
        Type     = "Task"
        Resource = "arn:aws:states:::dynamodb:updateItem" # appel direct à DynamoDB, sans Lambda
        Arguments = {
          TableName = var.table_name # ② une nouvelle entrée du module
          Key = {
            id = { S = "{% 'stats#' & $week & '#' & $activity.sport.S %}" }
          }
          UpdateExpression         = "ADD #count :one, activity_ids :ids"
          ConditionExpression      = "NOT contains(activity_ids, :id)" # ③ quelle fonction teste « la liste contient » ?
          ExpressionAttributeNames = { "#count" = "count" }
          ExpressionAttributeValues = {
            ":one" = { N = "1" }
            ":ids" = { SS = ["{% $activity.id.S %}"] }
            ":id"  = { S = "{% $activity.id.S %}" }
          }
        }
        Retry = [{
          ErrorEquals     = ["DynamoDB.ProvisionedThroughputExceededException", "DynamoDB.ThrottlingException", "DynamoDB.InternalServerError"] # erreurs passagères uniquement
          IntervalSeconds = 2
          MaxAttempts     = 3
          BackoffRate     = 2
        }]
        Catch = [{
          ErrorEquals = ["DynamoDB.ConditionalCheckFailedException"] # ④ l'erreur d'une condition refusée (vue au M2)
          Next        = "DejaComptee"
        }]
        End = true
      }

      # Un doublon n'est pas une erreur : l'exécution réussit
      DejaComptee = { Type = "Succeed" }
    }
  })
}

# ── Rôle de la Step Function : écrire les stats dans la table ──
data "aws_iam_policy_document" "stats_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["states.amazonaws.com"] # a
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id] # défini dans pipe.tf, même module
    }
  }
}

resource "aws_iam_role" "stats" {
  name               = "training-events-weekly-stats"
  assume_role_policy = data.aws_iam_policy_document.stats_assume.json # le document de « qui peut endosser »
}

data "aws_iam_policy_document" "stats" {
  statement {
    actions   = ["dynamodb:UpdateItem"] # b
    resources = [var.table_arn]         # c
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

resource "aws_iam_role_policy" "stats" {
  name   = "stats"
  role   = aws_iam_role.stats.id
  policy = data.aws_iam_policy_document.stats.json
}

# ── Rôle de la règle : lancer la Step Function ──
data "aws_iam_policy_document" "rule_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"] # d
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id] # défini dans pipe.tf, même module
    }
  }
}

resource "aws_iam_role" "rule_to_stats" {
  name               = "training-events-rule-to-stats"
  assume_role_policy = data.aws_iam_policy_document.rule_assume.json
}

data "aws_iam_policy_document" "rule_to_stats" {
  statement {
    actions   = ["states:StartExecution"]                # e
    resources = [aws_sfn_state_machine.weekly_stats.arn] # le nom ① de ta machine à états (1re ligne de stats.tf)
  }
}

resource "aws_iam_role_policy" "rule_to_stats" {
  name   = "rule-to-stats"
  role   = aws_iam_role.rule_to_stats.id
  policy = data.aws_iam_policy_document.rule_to_stats.json
}

resource "aws_cloudwatch_event_target" "stats" {
  rule           = aws_cloudwatch_event_rule.activity_recorded.name # la règle existante (nom ①)
  event_bus_name = aws_cloudwatch_event_bus.training.name           # le NOM du bus
  arn            = aws_sfn_state_machine.weekly_stats.arn           # la cible : ta machine à états
  role_arn       = aws_iam_role.rule_to_stats.arn                   # le rôle qui donne le droit de la lancer

  retry_policy {
    maximum_retry_attempts       = 3    # ton choix, comme pour le Pipe
    maximum_event_age_in_seconds = 3600 # abandonner après 1 h au lieu de 24 h
  }

  dead_letter_config {
    arn = aws_sqs_queue.events_dlq.arn
  }
}