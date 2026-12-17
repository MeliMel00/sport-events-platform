# Ingestion n°2 : un CSV déposé sur S3 → Lambda import_csv → SQS

data "aws_caller_identity" "current" {}

# Le bucket d'import, privé
resource "aws_s3_bucket" "imports" {
  bucket_prefix = "training-events-imports-"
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
}

module "import_csv" {
  source = "../lambda_function"

  name        = "training-events-import-csv"
  source_dir  = "${var.src_dir}/import_csv"
  timeout     = 120
  policy_json = data.aws_iam_policy_document.import_csv.json

  environment = {
    QUEUE_URL = aws_sqs_queue.activities.url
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
