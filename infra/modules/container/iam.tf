# Deux rôles, deux acteurs :
#   execution → l'agent ECS, AVANT le démarrage (télécharger l'image, créer les logs)
#   task      → ton code server.ts, PENDANT qu'il tourne (Scan DynamoDB)
data "aws_caller_identity" "current" {}

# Les deux rôles font confiance au même service : celui qui fait tourner les tâches ECS.
data "aws_iam_policy_document" "ecs_tasks_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"] # ① le service « tâches ECS » (indice : ecs-____.amazonaws.com)
    }
    condition { # confused deputy, comme au M4
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

# --- execution : le déménageur ---
resource "aws_iam_role" "execution" {
  name_prefix        = "training-events-ecs-exec-"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_trust.json
}

resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy" # ② la politique gérée par AWS pour CE rôle (indice : AmazonECSTask____________Policy)
}

# --- task : ton code ---
resource "aws_iam_role" "task" {
  name_prefix        = "training-events-ecs-task-"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_trust.json
}

data "aws_iam_policy_document" "task" {
  statement {
    actions   = ["dynamodb:Scan"] # ③ la seule action que fait server.ts (regarde la commande importée)
    resources = [var.table_arn]
  }
}

resource "aws_iam_role_policy" "task" {
  name   = "read-stats"
  role   = aws_iam_role.task.id # ④ quel rôle, execution ou task ?
  policy = data.aws_iam_policy_document.task.json
}
