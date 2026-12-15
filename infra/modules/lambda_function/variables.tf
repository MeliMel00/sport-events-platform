variable "name" {
  description = "Nom complet de la fonction, réutilisé pour le rôle et le groupe de logs"
  type        = string
}

variable "source_dir" {
  description = "Dossier du code compilé à zipper (dist/<fonction>/handler.mjs)"
  type        = string
}

variable "policy_json" {
  description = "Droits en plus de l'écriture des logs (document de politique IAM en JSON)"
  type        = string
  default     = null
}

variable "timeout" {
  description = "Durée maximale d'une invocation, en secondes"
  type        = number
  default     = 3
}

variable "environment" {
  description = "Variables d'environnement de la fonction"
  type        = map(string)
  default     = {}
}

variable "log_retention_days" {
  type    = number
  default = 7
}
