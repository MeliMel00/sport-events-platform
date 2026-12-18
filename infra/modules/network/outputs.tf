output "vpc_id" {
  value = aws_vpc.this.id
}

# Les ID des 2 sous-réseaux privés (là où ira la Lambda).
output "private_subnet_ids" {
  value = [for key, subnet in aws_subnet.this : subnet.id if !local.subnets[key].public]
}

# La partie 2 (endpoints) aura besoin de cette table.
output "private_route_table_id" {
  value = aws_route_table.private.id
}

# Partie 3 : le pare-feu à poser sur la Lambda.
output "lambda_security_group_id" {
  value = aws_security_group.lambda.id
}

# M8 : l'ALB se place dans les sous-réseaux PUBLICS
output "public_subnet_ids" {
  value = [for key, subnet in aws_subnet.this : subnet.id if local.subnets[key].public] # ① la même expression que private_subnet_ids, mais en gardant les PUBLICS
}
