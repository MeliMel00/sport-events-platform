variable "src_dir" {
  description = "Dossier src/ du repo, qui contient le code des Lambdas"
  type        = string
}

variable "queue_arn" {
  description = "File à consommer, fournie par l'étape ingestion"
  type        = string
}
