# Qui a le droit d'utiliser le rôle : le service Lambda
data "aws_iam_policy_document" "assume_lambda" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "hello" {
  name               = "training-events-hello"
  assume_role_policy = data.aws_iam_policy_document.assume_lambda.json
}

# Où vont les logs, et combien de temps ils sont gardés
resource "aws_cloudwatch_log_group" "hello" {
  name              = "/aws/lambda/training-events-hello"
  retention_in_days = 7
}

# Ce que la Lambda a le droit de faire : écrire ses logs, rien d'autre
data "aws_iam_policy_document" "hello_logs" {
  statement {
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = ["${aws_cloudwatch_log_group.hello.arn}:*"]
  }
}

resource "aws_iam_role_policy" "hello_logs" {
  name   = "write-logs"
  role   = aws_iam_role.hello.id
  policy = data.aws_iam_policy_document.hello_logs.json
}

# Fabrique le zip à partir de ton code
data "archive_file" "hello" {
  type        = "zip"
  source_dir  = "${path.module}/../src/hello"
  output_path = "${path.module}/build/hello.zip"
}

resource "aws_lambda_function" "hello" {
  function_name    = "training-events-hello"
  role             = aws_iam_role.hello.arn
  handler          = "handler.lambda_handler"
  runtime          = "python3.13"
  architectures    = ["arm64"]
  filename         = data.archive_file.hello.output_path
  source_code_hash = data.archive_file.hello.output_base64sha256

  # Le groupe de logs et les droits doivent exister avant la Lambda
  depends_on = [
    aws_cloudwatch_log_group.hello,
    aws_iam_role_policy.hello_logs,
  ]
}