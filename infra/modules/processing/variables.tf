variable "src_dir" {
  description = "Dossier dist/ du repo : le code des Lambdas compilé par npm run build"
  type        = string
}

variable "queue_arn" {
  description = "File à consommer, fournie par l'étape ingestion"
  type        = string
}

# M7 : reçues de la racine (qui les tient du module network), transmises au module lambda_function.
variable "subnet_ids" {
  description = "Sous-réseaux privés de process_activity"
  type        = list(string)
}

variable "security_group_ids" {
  description = "Security group de process_activity"
  type        = list(string)
}
