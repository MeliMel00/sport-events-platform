# Ingestion n°1 : POST /activities → API Gateway HTTP API → SQS

# Le badge : API Gateway a le droit d'utiliser ce rôle
data "aws_iam_policy_document" "assume_apigateway" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["apigateway.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "api_to_sqs" {
  name               = "training-events-api-to-sqs"
  assume_role_policy = data.aws_iam_policy_document.assume_apigateway.json
}

# Ce que ce badge autorise : déposer dans cette file, rien d'autre
data "aws_iam_policy_document" "api_to_sqs" {
  statement {
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.activities.arn]
  }
}

resource "aws_iam_role_policy" "api_to_sqs" {
  name   = "send-to-activities"
  role   = aws_iam_role.api_to_sqs.id
  policy = data.aws_iam_policy_document.api_to_sqs.json
}

resource "aws_apigatewayv2_api" "http" {
  name          = "training-events"
  protocol_type = "HTTP"
}

# Le coursier : envoie le corps de la requête dans SQS
resource "aws_apigatewayv2_integration" "sqs" {
  api_id                 = aws_apigatewayv2_api.http.id
  integration_type       = "AWS_PROXY"
  integration_subtype    = "SQS-SendMessage"
  credentials_arn        = aws_iam_role.api_to_sqs.arn
  payload_format_version = "1.0"

  request_parameters = {
    QueueUrl    = aws_sqs_queue.activities.url
    MessageBody = "$request.body"
  }
}

# La porte : POST /activities
resource "aws_apigatewayv2_route" "post_activities" {
  api_id             = aws_apigatewayv2_api.http.id
  route_key          = "POST /activities"
  target             = "integrations/${aws_apigatewayv2_integration.sqs.id}"
  authorization_type = "AWS_IAM"
}

# Une ligne JSON par requête reçue par l'API
resource "aws_cloudwatch_log_group" "api_access" {
  name              = "/aws/apigateway/training-events-http"
  retention_in_days = 7
}

# La publication, avec une limite de débit et un journal d'accès
resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.http.id
  name        = "$default"
  auto_deploy = true

  default_route_settings {
    throttling_rate_limit  = 5
    throttling_burst_limit = 10
  }

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api_access.arn
    format = jsonencode({
      requestId = "$context.requestId"
      ip        = "$context.identity.sourceIp"
      caller    = "$context.identity.caller" # qui a signé la requête (API en IAM)
      method    = "$context.httpMethod"
      path      = "$context.path"
      status    = "$context.status"
      latency   = "$context.responseLatency"
      error     = "$context.error.message"
    })
  }
}