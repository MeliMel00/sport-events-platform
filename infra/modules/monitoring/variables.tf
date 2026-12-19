variable "notification_email" {
  description = "Email qui reçoit les alertes (DLQ, erreurs, échecs)"
  type        = string
  sensitive   = true # Terraform masque la valeur dans le plan et les logs
}

variable "events_dlq_name" {
  description = "Nom de la DLQ du module events, à surveiller"
  type        = string
}
variable "import_failures_name" {
  description = "File des échecs d'import_csv (destination asynchrone), à surveiller"
  type        = string
}

variable "ingestion_dlq_name" {
  description = "Nom de la DLQ du module ingestion, à surveiller"
  type        = string
}

variable "process_function_name" {
  description = "Nom de la Lambda process_activity, à surveiller"
  type        = string
}

variable "pipe_name" {
  description = "Nom du Pipe stream → bus, à surveiller"
  type        = string
}

variable "state_machine_arn" {
  description = "ARN de la machine à états weekly_stats, à surveiller"
  type        = string
}

variable "summary_state_machine_arn" {
  description = "ARN de la machine à états weekly_summary, à surveiller"
  type        = string
}
