variable "stream_arn" {
  description = "stream de la table des activités, fourni par l'étape processing"
  type        = string
}

variable "notification_email" {
  description = "notification email, déclenché par nouvel ajout dans la table"
  type        = string
  sensitive   = true # Terraform masque la valeur dans le plan et les logs
}

variable "table_name" {
  description = "Nom de la table des activités, fourni par l'étape processing"
  type        = string
}

variable "table_arn" {
  description = "ARN de la table des activités, fourni par l'étape processing"
  type        = string
}