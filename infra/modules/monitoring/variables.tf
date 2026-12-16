variable "notification_email" {
  description = "Email qui reçoit les alertes (DLQ, erreurs, échecs)"
  type        = string
  sensitive   = true # Terraform masque la valeur dans le plan et les logs
}

variable "events_dlq_name" {
  description = "Nom de la DLQ du module events, à surveiller"
  type        = string
}