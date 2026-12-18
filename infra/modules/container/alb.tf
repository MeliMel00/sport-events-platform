# Partie 4 : l'ALB (dans les sous-réseaux PUBLICS) devant les tâches (dans les PRIVÉS).
#
#   Internet ──80──▶ [SG alb] ALB ──8080──▶ [SG tasks] tâches
#                                    ▲
#               la règle d'entrée des tâches désigne le SG de l'ALB, pas une plage d'IP

# --- Pare-feu 1 : l'ALB ---
resource "aws_security_group" "alb" {
  name_prefix = "training-events-alb-"
  description = "ALB : HTTP depuis Internet"
  vpc_id      = var.vpc_id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP depuis Internet (labo : pas de nom de domaine, donc pas de HTTPS)"
  ip_protocol       = "tcp"
  from_port         = 80 # ① le port HTTP
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0" # ② la plage qui veut dire « tout Internet »
}

resource "aws_vpc_security_group_egress_rule" "alb_to_tasks" {
  security_group_id            = aws_security_group.alb.id
  description                  = "Vers les taches seulement"
  ip_protocol                  = "tcp"
  from_port                    = 8080
  to_port                      = 8080
  referenced_security_group_id = aws_security_group.tasks.id
}

# --- Pare-feu 2 : les tâches ---
resource "aws_security_group" "tasks" {
  name_prefix = "training-events-tasks-"
  description = "Taches stats-api : entree depuis le SG ALB seulement"
  vpc_id      = var.vpc_id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "tasks_from_alb" {
  security_group_id            = aws_security_group.tasks.id
  description                  = "Depuis le SG ALB seulement"
  ip_protocol                  = "tcp"
  from_port                    = 8080 # ③ le port du conteneur
  to_port                      = 8080
  referenced_security_group_id = aws_security_group.alb.id # ④ LA notion du jalon : qui a le droit d'entrer ?
}

resource "aws_vpc_security_group_egress_rule" "tasks_https" {
  security_group_id = aws_security_group.tasks.id
  description       = "HTTPS vers les endpoints (ECR, Logs, S3, DynamoDB) ; aucune route vers Internet dans tous les cas"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

# --- L ALB ---
resource "aws_lb" "this" {
  name                       = "training-events"
  load_balancer_type         = "application"
  internal                   = false                 # ⑤ true (joignable seulement depuis le VPC) ou false (joignable depuis Internet) ?
  subnets                    = var.public_subnet_ids # ⑥ quelle variable : les sous-réseaux publics ou privés ?
  security_groups            = [aws_security_group.alb.id]
  drop_invalid_header_fields = true
}

# Le groupe de cibles : la liste des tâches vers lesquelles l'ALB répartit.
resource "aws_lb_target_group" "this" {
  name_prefix          = "stats-"
  port                 = 8080
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "ip" # ⑦ instance (une machine EC2) ou ip (une ENI) ? Avec awsvpc, chaque tâche a sa propre ENI…
  deregistration_delay = 30   # 300 s par défaut : on raccourcit pour le labo

  health_check {
    path                = "/health" # ⑧ la route de santé de server.ts
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }
}
