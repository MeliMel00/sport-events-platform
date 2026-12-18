# Une Lambda Node.js complète : rôle, logs, droits, code.
# Chaque appel du module crée une fonction isolée, avec son propre rôle.

# Qui a le droit d'utiliser le rôle : le service Lambda
data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = var.name
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

# Groupe de logs géré par Terraform, pour maîtriser la rétention
resource "aws_cloudwatch_log_group" "this" {
  name              = "/aws/lambda/${var.name}"
  retention_in_days = var.log_retention_days
}

# Droits de base : écrire ses logs, rien d'autre
data "aws_iam_policy_document" "logs" {
  statement {
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.this.arn}:*"]
  }
  statement {
    actions   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords", "xray:GetSamplingRules", "xray:GetSamplingTargets"]
    resources = ["*"] # X-Ray n'accepte pas de ressource précise
  }
}

# Droits de base + droits propres à la fonction, fusionnés en un document
data "aws_iam_policy_document" "this" {
  source_policy_documents = compact([
    data.aws_iam_policy_document.logs.json,
    var.policy_json,
  ])
}

resource "aws_iam_role_policy" "this" {
  name   = "execution"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.this.json
}

data "archive_file" "this" {
  type        = "zip"
  source_dir  = var.source_dir
  output_path = "${path.root}/.build/${var.name}.zip"
}

resource "aws_lambda_function" "this" {
  function_name    = var.name
  role             = aws_iam_role.this.arn
  handler          = "handler.handler"
  runtime          = "nodejs24.x"
  architectures    = ["arm64"]
  timeout          = var.timeout
  filename         = data.archive_file.this.output_path
  source_code_hash = data.archive_file.this.output_base64sha256

  dynamic "environment" {
    for_each = length(var.environment) > 0 ? [1] : []
    content {
      variables = var.environment
    }
  }

  # Le bloc vpc_config n'existe que si on a donné des sous-réseaux (même logique que environment ci-dessus)
  dynamic "vpc_config" {
    for_each = length(var.subnet_ids) > 0 ? [1] : []
    content {
      subnet_ids         = var.subnet_ids
      security_group_ids = var.security_group_ids
    }
  }

  # Le groupe de logs et les droits doivent exister avant la Lambda
  depends_on = [
    aws_cloudwatch_log_group.this,
    aws_iam_role_policy.this,
    aws_iam_role_policy_attachment.vpc, # sans ce droit, AWS refuse de créer la fonction dans le VPC
  ]

  tracing_config {
    mode = "Active" # trace chaque invocation échantillonnée, même sans trace en amont
  }
}

# Pour vivre dans un VPC, le service Lambda doit créer / supprimer des ENI au nom de la fonction.
# Politique gérée par AWS : ec2:CreateNetworkInterface, DescribeNetworkInterfaces, DeleteNetworkInterface… (+ logs)
resource "aws_iam_role_policy_attachment" "vpc" {
  count = length(var.subnet_ids) > 0 ? 1 : 0 # seulement si la Lambda est dans un VPC

  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}
