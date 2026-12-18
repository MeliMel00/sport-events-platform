variable "notification_email" {
  description = "notification email, déclenché par nouvel ajout dans la table"
  type        = string
  sensitive   = true # Terraform masque la valeur dans le plan et les logs
}
variable "image_tag" {
  description = "Tag de l'image stats_api dans ECR (le SHA du commit, fourni par deploy.yml)"
  type        = string
}
