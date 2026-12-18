# Le security group de process_activity (son pare-feu personnel, posé sur ses ENI).
# Règle d'or : aucune entrée, une seule sortie : HTTPS vers DynamoDB. Remplis les ___ .

resource "aws_security_group" "lambda" {
  name_prefix = "sport-events-platform-lambda-"
  description = "process_activity : aucune entree, sortie HTTPS vers DynamoDB uniquement"
  vpc_id      = aws_vpc.this.id

  tags = { Name = "sport-events-platform-lambda" }

  lifecycle {
    create_before_destroy = true # nouveau groupe créé avant de supprimer l'ancien (la Lambda n'est jamais sans groupe)
  }
}

# Pas de règle d'entrée (ingress) : c'est le service Lambda qui invoque la fonction, personne n'ouvre de connexion vers elle.

resource "aws_vpc_security_group_egress_rule" "lambda_to_dynamodb" {
  security_group_id = aws_security_group.lambda.id
  description       = "HTTPS vers DynamoDB, a travers le gateway endpoint"

  ip_protocol    = "tcp"                                    # tcp ou udp ? (HTTPS)
  from_port      = 443                                      # le port de HTTPS
  to_port        = 443                                      # le même : on n'ouvre qu'un seul port
  prefix_list_id = aws_vpc_endpoint.dynamodb.prefix_list_id # la liste des adresses de DynamoDB (attribut de l'endpoint)
}
