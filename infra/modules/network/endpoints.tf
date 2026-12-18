# M7, partie 2 : points de terminaison de passerelle (gateway endpoints) S3 et DynamoDB.
# Gratuits. Ils ne créent pas d'ENI : ils ajoutent une route (vers une « prefix list » AWS) dans les tables choisies.
# Remplis les ___ .

data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${data.aws_region.current.region}.dynamodb" # le nom du service, en minuscules
  vpc_endpoint_type = "Gateway"                                                  # Gateway ou Interface ?
  route_table_ids   = [aws_route_table.private.id]                               # quelle table doit apprendre la route ?
  policy            = data.aws_iam_policy_document.dynamodb_endpoint.json

  tags = { Name = "training-events-dynamodb" }
}

# Politique d'endpoint : elle ne remplace pas le rôle IAM de la Lambda, elle s'AJOUTE (il faut l'accord des deux).
# Elle filtre QUOI on peut faire à travers l'endpoint, pas QUI : d'où le principal "*".
data "aws_iam_policy_document" "dynamodb_endpoint" {
  statement {
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    actions   = ["dynamodb:PutItem", "dynamodb:Scan"] # la/les action(s) DynamoDB qu'utilise process_activity (regarde son rôle dans modules/processing)
    resources = [var.table_arn]                       # uniquement notre table
  }
}

# S3 : process_activity n'en a pas besoin aujourd'hui, mais l'endpoint est gratuit et utile au M8.
# Politique : seulement les buckets de NOTRE compte (bloque l'exfiltration vers un bucket étranger).
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${data.aws_region.current.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]
  policy            = data.aws_iam_policy_document.s3_endpoint.json

  tags = { Name = "training-events-s3" }
}

data "aws_iam_policy_document" "s3_endpoint" {
  statement {
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    actions   = ["s3:*"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceAccount" # clé globale : le compte PROPRIÉTAIRE de la ressource visée
      values   = [data.aws_caller_identity.current.account_id]
    }
  }

  # M8 : les couches des images ECR sont dans un bucket qui appartient à AWS (pas à ton compte)
  statement {
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    actions   = ["s3:GetObject"]                                                                # ① seulement LIRE un objet : quelle action S3 ?
    resources = ["arn:aws:s3:::prod-${data.aws_region.current.region}-starport-layer-bucket/*"] # ② tous les objets du bucket
  }
}

# --- M8 : endpoints INTERFACE pour les tâches Fargate privées ---
# Une tâche qui démarre doit : 1) demander à ECR quelle image prendre (ecr.api)
# 2) télécharger l'image (ecr.dkr, puis les couches dans S3 → gateway S3 déjà là)
# 3) envoyer ses logs (logs).
locals {
  interface_services = ["ecr.api", "ecr.dkr", "logs"]
}

# Le pare-feu des ENI des endpoints : qui a le droit de leur parler ?
resource "aws_security_group" "endpoints" {
  name_prefix = "training-events-endpoints-"
  description = "Endpoints interface : HTTPS depuis le VPC"
  vpc_id      = aws_vpc.this.id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_https" {
  security_group_id = aws_security_group.endpoints.id
  description       = "HTTPS depuis tout le VPC"
  ip_protocol       = "tcp"
  from_port         = 443 # ① les appels aux API AWS passent toujours par quel port ?
  to_port           = 443
  cidr_ipv4         = aws_vpc.this.cidr_block # ② la plage de TOUT le VPC (lis-la sur la ressource aws_vpc.this)
}

resource "aws_vpc_endpoint" "interface" {
  for_each = toset(local.interface_services)

  vpc_id              = aws_vpc.this.id
  service_name        = "com.amazonaws.${data.aws_region.current.region}.${each.value}"
  vpc_endpoint_type   = "Interface"                                                                    # ③ Gateway ou Interface ?
  subnet_ids          = [for key, subnet in aws_subnet.this : subnet.id if !local.subnets[key].public] # ④ une ENI dans chaque sous-réseau... public ou privé ? (un local ou une sortie existe déjà, cherche)
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true # ⑤ true ou false ? (voir la question dans le chat)
}
