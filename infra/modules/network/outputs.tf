output "vpc_id" {
  value = aws_vpc.this.id
}

# Les ID des 2 sous-réseaux privés (là où ira la Lambda).
output "private_subnet_ids" {
  value = [for key, subnet in aws_subnet.this : subnet.id if !local.subnets[key].public]
}

# Les endpoints gateway y ajoutent leurs routes.
output "private_route_table_id" {
  value = aws_route_table.private.id
}

# Le pare-feu à poser sur la Lambda.
output "lambda_security_group_id" {
  value = aws_security_group.lambda.id
}

# L'ALB se place dans les sous-réseaux PUBLICS
output "public_subnet_ids" {
  value = [for key, subnet in aws_subnet.this : subnet.id if local.subnets[key].public]
}
