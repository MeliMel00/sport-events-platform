data "aws_region" "current" {}

# Le dépôt d'images (rempli par GitHub Actions)
resource "aws_ecr_repository" "this" {
  name                 = "sport-events-platform-stats-api"
  image_tag_mutability = "IMMUTABLE" # un tag = une image, pour toujours (on tague avec le SHA du commit)
  force_delete         = true        # labo : le destroy supprime aussi les images

  image_scanning_configuration {
    scan_on_push = true # recherche de failles à chaque push
  }
}

resource "aws_cloudwatch_log_group" "this" {
  name              = "/ecs/sport-events-platform-stats-api"
  retention_in_days = 7
}

# ECS crée ce groupe lui-même s'il n'existe pas, et il survivrait alors au destroy.
resource "aws_cloudwatch_log_group" "container_insights" {
  name              = "/aws/ecs/containerinsights/sport-events-platform/performance"
  retention_in_days = 1
}

resource "aws_ecs_cluster" "this" {
  name = "sport-events-platform"

  depends_on = [aws_cloudwatch_log_group.container_insights]

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

# La « recette » d'une tâche : quelle image, combien de CPU/mémoire, quels rôles, quels ports.
resource "aws_ecs_task_definition" "this" {
  family                   = "sport-events-platform-stats-api"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc" # chaque tâche a sa propre ENI (seul mode possible sur Fargate)
  cpu                      = 256      # 0,25 vCPU
  memory                   = 512      # Mo
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64" # comme les runners GitHub qui construisent l'image
  }

  container_definitions = jsonencode([{
    name                   = "stats-api"
    image                  = "${aws_ecr_repository.this.repository_url}:${var.image_tag}"
    essential              = true
    readonlyRootFilesystem = true # le conteneur n'écrit rien sur disque

    portMappings = [{
      containerPort = 8080 # port écouté par server.ts
      protocol      = "tcp"
    }]

    environment = [{
      name  = "TABLE_NAME"
      value = var.table_name
    }]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.this.name
        awslogs-region        = data.aws_region.current.region
        awslogs-stream-prefix = "stats-api"
      }
    }
  }])
}

# Le « gérant » : garde N tâches en vie, en relance une si elle meurt.
resource "aws_ecs_service" "this" {
  name            = "sport-events-platform-stats-api"
  cluster         = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.this.arn
  launch_type     = "FARGATE"
  desired_count   = 2 # une tâche par zone

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [aws_security_group.tasks.id]
    assign_public_ip = false # sous-réseaux privés, sans route vers Internet
  }

  # Le service inscrit chaque tâche dans le groupe de cibles de l'ALB
  load_balancer {
    target_group_arn = aws_lb_target_group.this.arn
    container_name   = "stats-api"
    container_port   = 8080
  }

  depends_on = [aws_lb_listener.http]
}
