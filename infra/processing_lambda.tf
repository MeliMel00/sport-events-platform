# Traitement : SQS → Lambda process_activity → DynamoDB

# Rôle d'exécution : lire la file, écrire dans la table
data "aws_iam_policy_document" "process_activity" {
  statement {
    actions = [
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:GetQueueAttributes",
    ]
    resources = [aws_sqs_queue.activities.arn]
  }

  statement {
    actions   = ["dynamodb:PutItem"]
    resources = [aws_dynamodb_table.activities.arn]
  }
}

module "process_activity" {
  source = "./modules/lambda_function"

  name        = "training-events-process-activity"
  source_dir  = "${path.module}/../src/process_activity"
  timeout     = 10
  policy_json = data.aws_iam_policy_document.process_activity.json

  environment = {
    TABLE_NAME = aws_dynamodb_table.activities.name
  }
}

# Le branchement : Lambda interroge la file et reçoit les messages par lots
resource "aws_lambda_event_source_mapping" "activities" {
  event_source_arn        = aws_sqs_queue.activities.arn
  function_name           = module.process_activity.function_name
  batch_size              = 10
  function_response_types = ["ReportBatchItemFailures"]
}
