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
    actions   = ["dynamodb:PutItem"] # la/les action(s) DynamoDB qu'utilise process_activity (regarde son rôle dans modules/processing)
    resources = [var.table_arn]      # uniquement notre table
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
}
