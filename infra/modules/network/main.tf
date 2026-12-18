# Module network (M7, partie 1) : VPC sur 2 zones, 2 sous-réseaux publics + 2 privés, Internet Gateway, tables de routage.
# Remplis les ___ . Pas de NAT : le privé n'aura jamais Internet.

locals {
  azs = ["euw3-az1", "euw3-az2"]

  # Une entrée par sous-réseau. La clé (public-a…) sert de nom lisible et de clé for_each.
  subnets = {
    public-a  = { az = local.azs[0], cidr = "10.0.0.0/24", public = true }
    public-b  = { az = local.azs[1], cidr = "10.0.1.0/24", public = true }
    private-a = { az = local.azs[0], cidr = "10.0.10.0/24", public = false }
    private-b = { az = local.azs[1], cidr = "10.0.11.0/24", public = false }
  }
}

resource "aws_vpc" "this" {
  cidr_block           = "10.0.0.0/16" # le bloc entier du VPC (/16)
  enable_dns_support   = true          # indispensables plus tard pour les endpoints
  enable_dns_hostnames = true

  tags = { Name = "training-events" }
}

# Security group par défaut du VPC : on lui retire toutes ses règles (personne ne doit l'utiliser par accident).
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id
}

resource "aws_subnet" "this" {
  for_each = local.subnets

  vpc_id                  = aws_vpc.this.id # indice : « Où suis-je ? » → ressource du même module
  cidr_block              = each.value.cidr
  availability_zone_id    = each.value.az
  map_public_ip_on_launch = false # même en public : aucune IP publique automatique

  tags = { Name = "training-events-${each.key}" }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
}

# Table des sous-réseaux publics : la route locale (automatique) + une sortie vers Internet.
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0" # « toutes les destinations »
    gateway_id = aws_internet_gateway.this.id
  }

  tags = { Name = "training-events-public" }
}

# Table des sous-réseaux privés : seulement la route locale. Les endpoints (partie 2) y ajouteront leurs routes.
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id

  tags = { Name = "training-events-private" }
}

resource "aws_route_table_association" "this" {
  for_each = local.subnets

  subnet_id      = aws_subnet.this[each.key].id
  route_table_id = each.value.public ? aws_route_table.public.id : aws_route_table.private.id # condition ? si_vrai : si_faux
}
