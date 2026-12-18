# Le pipeline, étape par étape.
# Chaque étape est un dossier de modules/ ; ici, on ne fait que les brancher entre elles.
#
#   ingestion  : API + import CSV → file SQS (+ DLQ)
#   processing : file SQS → Lambda → DynamoDB
#   events     : stream DynamoDB → bus EventBridge training-events (Pipe, SNS, Step Functions à venir)

locals {
  src_dir = "${path.root}/../dist" # code compilé par `npm run build`
}

module "ingestion" {
  source = "./modules/ingestion"

  src_dir = local.src_dir

  front_url    = module.frontend.url
  jwt_issuer   = module.auth.issuer
  jwt_audience = module.auth.client_id
}

module "processing" {
  source = "./modules/processing"

  src_dir   = local.src_dir
  queue_arn = module.ingestion.queue_arn # la sortie d'une étape devient l'entrée de la suivante

  # M7 : la racine lit les sorties de network et les donne à processing
  subnet_ids         = module.network.private_subnet_ids
  security_group_ids = [module.network.lambda_security_group_id] # un id → liste d'un élément
}

# M7 : le réseau (VPC, endpoints, security group). Il reçoit l'ARN de la table pour la politique de l'endpoint.
module "network" {
  source = "./modules/network"

  table_arn = module.processing.table_arn
}

module "events" {
  source = "./modules/events"

  stream_arn = module.processing.stream_arn

  notification_email = var.notification_email

  table_name = module.processing.table_name

  table_arn = module.processing.table_arn
}

module "monitoring" {
  source = "./modules/monitoring"

  notification_email = var.notification_email

  events_dlq_name       = module.events.dlq_name
  ingestion_dlq_name    = module.ingestion.dlq_name
  import_failures_name  = module.ingestion.import_failures_name
  process_function_name = module.processing.function_name
  pipe_name             = module.events.pipe_name
  state_machine_arn     = module.events.state_machine_arn
}

module "frontend" {
  source = "./modules/frontend"
}

# Le front d'abord (son URL), puis Cognito (qui renvoie vers cette URL), puis l'API (qui vérifie les jetons)
module "auth" {
  source = "./modules/auth"

  front_url = module.frontend.url
}
