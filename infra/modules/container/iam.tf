# Deux rôles, deux acteurs :
#   execution → l'agent ECS, AVANT le démarrage (télécharger l'image, créer les logs)
#   task      → le code de server.ts, PENDANT qu'il tourne (Scan DynamoDB)
data "aws_caller_identity" "current" {}

# Les deux rôles font confiance au même service : celui qui fait tourner les tâches ECS.
data "aws_iam_policy_document" "ecs_tasks_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
    condition { # protection contre le « confused deputy »
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

# --- execution : le déménageur ---
resource "aws_iam_role" "execution" {
  name_prefix        = "sport-events-platform-ecs-exec-"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_trust.json
}

resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy" # politique gérée par AWS : tirer l'image, écrire les logs
}

# --- task : le code de l'API ---
resource "aws_iam_role" "task" {
  name_prefix        = "sport-events-platform-ecs-task-"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_trust.json
}

data "aws_iam_policy_document" "task" {
  statement {
    actions   = ["dynamodb:Scan"] # la seule action que fait server.ts
    resources = [var.table_arn]
  }
}

resource "aws_iam_role_policy" "task" {
  name   = "read-stats"
  role   = aws_iam_role.task.id
  policy = data.aws_iam_policy_document.task.json
}
