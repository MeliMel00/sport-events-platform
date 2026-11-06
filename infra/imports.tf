data "aws_caller_identity" "current" {}

# Le bucket d'import, privé
resource "aws_s3_bucket" "imports" {
  bucket_prefix = "training-events-imports-"
  force_destroy = true # dev uniquement : destroy supprime aussi les fichiers
}

resource "aws_s3_bucket_public_access_block" "imports" {
  bucket                  = aws_s3_bucket.imports.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_cloudwatch_log_group" "import_csv" {
  name              = "/aws/lambda/training-events-import-csv"
  retention_in_days = 7
}

resource "aws_iam_role" "import_csv" {
  name               = "training-events-import-csv"
  assume_role_policy = data.aws_iam_policy_document.assume_lambda.json
}

# Rôle d'exécution : ce que la Lambda a le droit de faire
data "aws_iam_policy_document" "import_csv" {
  statement {
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.import_csv.arn}:*"]
  }

  statement {
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.imports.arn}/*"]
  }

  statement {
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.activities.arn]
  }
}

resource "aws_iam_role_policy" "import_csv" {
  name   = "import-csv"
  role   = aws_iam_role.import_csv.id
  policy = data.aws_iam_policy_document.import_csv.json
}

data "archive_file" "import_csv" {
  type        = "zip"
  source_dir  = "${path.module}/../src/import_csv"
  output_path = "${path.module}/build/import_csv.zip"
}

resource "aws_lambda_function" "import_csv" {
  function_name    = "training-events-import-csv"
  role             = aws_iam_role.import_csv.arn
  handler          = "handler.lambda_handler"
  runtime          = "python3.13"
  architectures    = ["arm64"]
  timeout          = 120
  filename         = data.archive_file.import_csv.output_path
  source_code_hash = data.archive_file.import_csv.output_base64sha256

  environment {
    variables = {
      QUEUE_URL = aws_sqs_queue.activities.url
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.import_csv,
    aws_iam_role_policy.import_csv,
  ]
}

# Politique basée sur les ressources : S3 a le droit d'invoquer la Lambda
resource "aws_lambda_permission" "allow_s3" {
  statement_id   = "AllowS3Invoke"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.import_csv.function_name
  principal      = "s3.amazonaws.com"
  source_arn     = aws_s3_bucket.imports.arn
  source_account = data.aws_caller_identity.current.account_id
}

# Le déclencheur : un nouveau .csv lance la Lambda
resource "aws_s3_bucket_notification" "imports" {
  bucket = aws_s3_bucket.imports.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.import_csv.arn
    events              = ["s3:ObjectCreated:*"]
    filter_suffix       = ".csv"
  }

  depends_on = [aws_lambda_permission.allow_s3]
}
