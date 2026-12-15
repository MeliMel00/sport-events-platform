# Le pipeline, étape par étape.
# Chaque étape est un dossier de modules/ ; ici, on ne fait que les brancher entre elles.
#
#   ingestion  : API + import CSV → file SQS (+ DLQ)
#   processing : file SQS → Lambda → DynamoDB
#   events     : à venir au M3 (EventBridge, Step Functions, SNS)

locals {
  src_dir = "${path.root}/../dist" # code compilé par `npm run build`
}

module "ingestion" {
  source = "./modules/ingestion"

  src_dir = local.src_dir
}

module "processing" {
  source = "./modules/processing"

  src_dir   = local.src_dir
  queue_arn = module.ingestion.queue_arn # la sortie d'une étape devient l'entrée de la suivante
}
