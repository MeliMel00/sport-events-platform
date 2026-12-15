variable "notification_email" {
  description = "notification email, déclenché par nouvel ajout dans la table"
  type        = string
  sensitive   = true # Terraform masque la valeur dans le plan et les logs
}