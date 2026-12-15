variable "src_dir" {
  description = "Dossier dist/ du repo : le code des Lambdas compilé par npm run build"
  type        = string
}

variable "queue_arn" {
  description = "File à consommer, fournie par l'étape ingestion"
  type        = string
}
