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

# M7 : optionnel. Vide = Lambda hors VPC (comme avant). Rempli = Lambda dans ces sous-réseaux.
variable "subnet_ids" {
  description = "Sous-réseaux privés où placer les ENI de la fonction (vide = hors VPC)"
  type        = list(string)
  default     = [] # quelle valeur par défaut pour « pas de VPC » ? (une liste vide)
}

variable "security_group_ids" {
  description = "Security groups posés sur les ENI de la fonction"
  type        = list(string)
  default     = []
}
