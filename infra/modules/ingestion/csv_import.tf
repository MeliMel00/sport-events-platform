# Ingestion n°2 : un CSV déposé sur S3 → Lambda import_csv → SQS

data "aws_caller_identity" "current" {}

# Le bucket d'import, privé
resource "aws_s3_bucket" "imports" {
  bucket_prefix = "sport-events-platform-imports-"
  force_destroy = true # dev uniquement : destroy supprime aussi les fichiers
}

# Les CSV déposés ne servent plus une fois importés
resource "aws_s3_bucket_lifecycle_configuration" "imports" {
  bucket = aws_s3_bucket.imports.id

  rule {
    id     = "supprimer-vieux-csv"
    status = "Enabled"

    filter {} # vide = tous les objets du bucket

    expiration {
      days = 30
    }

    noncurrent_version_expiration {
      noncurrent_days = 7 # le bucket est versionné, les anciennes versions sont facturées aussi
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1 # uploads interrompus : invisibles mais facturés
    }
  }
}

resource "aws_s3_bucket_public_access_block" "imports" {
  bucket                  = aws_s3_bucket.imports.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Rôle d'exécution : lire les CSV, envoyer dans la file
data "aws_iam_policy_document" "import_csv" {
  statement {
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.imports.arn}/*"]
  }

  statement {
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.activities.arn]
  }

  # La destination en cas d'échec utilise le rôle d'exécution de la fonction
  statement {
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.import_failures.arn]
  }
}

module "import_csv" {
  source = "../lambda_function"

  name        = "sport-events-platform-import-csv"
  source_dir  = "${var.src_dir}/import_csv"
  timeout     = 120
  policy_json = data.aws_iam_policy_document.import_csv.json

  environment = {
    QUEUE_URL = aws_sqs_queue.activities.url
  }
}

# S3 invoque la Lambda en ASYNCHRONE : sans destination, après 2 nouveaux essais
# l'événement est jeté en silence (le CSV n'est jamais importé, personne n'est prévenu).
resource "aws_sqs_queue" "import_failures" {
  name                      = "sport-events-platform-import-failures"
  message_retention_seconds = 1209600 # 14 jours, le maximum
  sqs_managed_sse_enabled   = true
}

# Destination « en cas d'échec » plutôt qu'une DLQ classique : le message contient
# l'événement S3 d'origine ET l'erreur (type, message), donc on sait quoi rejouer et pourquoi.
resource "aws_lambda_function_event_invoke_config" "import_csv" {
  function_name                = module.import_csv.function_name
  maximum_retry_attempts       = 2    # valeur par défaut, écrite pour être explicite
  maximum_event_age_in_seconds = 3600 # au-delà d'1 h, l'événement part aussi en échec

  destination_config {
    on_failure {
      destination = aws_sqs_queue.import_failures.arn
    }
  }
}

# Politique basée sur les ressources : S3 a le droit d'invoquer la Lambda
resource "aws_lambda_permission" "allow_s3" {
  statement_id   = "AllowS3Invoke"
  action         = "lambda:InvokeFunction"
  function_name  = module.import_csv.function_name
  principal      = "s3.amazonaws.com"
  source_arn     = aws_s3_bucket.imports.arn
  source_account = data.aws_caller_identity.current.account_id
}

# Le déclencheur : un nouveau .csv lance la Lambda
resource "aws_s3_bucket_notification" "imports" {
  bucket = aws_s3_bucket.imports.id

  lambda_function {
    lambda_function_arn = module.import_csv.arn
    events              = ["s3:ObjectCreated:*"]
    filter_suffix       = ".csv"
  }

  depends_on = [aws_lambda_permission.allow_s3]
}

# Refuser toute requête qui n'est pas en HTTPS, même la mienne
data "aws_iam_policy_document" "imports_tls" {
  statement {
    effect  = "Deny" # un Deny explicite l'emporte sur tous les Allow
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.imports.arn,        # le bucket lui-même
      "${aws_s3_bucket.imports.arn}/*", # et tous ses fichiers
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"] # connexion non chiffrée
    }
  }
}

resource "aws_s3_bucket_policy" "imports" {
  bucket = aws_s3_bucket.imports.id
  policy = data.aws_iam_policy_document.imports_tls.json

  # S3 refuse 2 modifications simultanées du même bucket : on attend le blocage d'accès public
  depends_on = [aws_s3_bucket_public_access_block.imports]
}
