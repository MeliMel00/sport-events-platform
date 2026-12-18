# M7, partie 4a : VPC Flow Logs → S3 (le temps de la séance). Remplis les ___ .
# Une ligne par connexion : version compte eni ip_source ip_dest port_src port_dest protocole paquets octets début fin ACCEPT/REJECT statut

resource "aws_s3_bucket" "flow_logs" {
  bucket_prefix = "training-events-flow-logs-"
  force_destroy = true # détruit avec le reste, même plein
}

resource "aws_s3_bucket_public_access_block" "flow_logs" {
  bucket                  = aws_s3_bucket.flow_logs.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "flow_logs" {
  bucket = aws_s3_bucket.flow_logs.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "flow_logs" {
  bucket = aws_s3_bucket.flow_logs.id
  rule {
    id     = "expire"
    status = "Enabled"
    filter {}
    expiration {
      days = 7
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}

resource "aws_s3_bucket_versioning" "flow_logs" {
  bucket = aws_s3_bucket.flow_logs.id
  versioning_configuration {
    status = "Enabled"
  }
}

# Qui écrit les Flow Logs dans le bucket ? Un service AWS, pas toi.
data "aws_iam_policy_document" "flow_logs_bucket" {
  statement {
    sid       = "AWSLogDeliveryWrite"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.flow_logs.arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"]

    principals {
      type        = "Service"
      identifiers = ["delivery.logs.amazonaws.com"] # le service de LIVRAISON des logs (indice : livrer = ?)
    }

    # Anti « confused deputy » (vu au M4) : seulement pour NOTRE compte
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount" # le compte à l'ORIGINE de la demande (≠ ResourceAccount de l'endpoint S3)
      values   = [data.aws_caller_identity.current.account_id]
    }
    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
  }

  statement {
    sid       = "AWSLogDeliveryAclCheck"
    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.flow_logs.arn]
    principals {
      type        = "Service"
      identifiers = ["delivery.logs.amazonaws.com"] # le même
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount" # la même
      values   = [data.aws_caller_identity.current.account_id]
    }
  }

  statement {
    sid     = "TLSOnly" # comme le bucket d'import (M4)
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.flow_logs.arn,
      "${aws_s3_bucket.flow_logs.arn}/*",
    ]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "flow_logs" {
  bucket = aws_s3_bucket.flow_logs.id
  policy = data.aws_iam_policy_document.flow_logs_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.flow_logs]
}

resource "aws_flow_log" "this" {
  vpc_id               = aws_vpc.this.id
  traffic_type         = "ALL"                       # ACCEPT, REJECT ou ALL ? On veut voir les deux.
  log_destination_type = "s3"                        # cloud-watch-logs ou s3 ?
  log_destination      = aws_s3_bucket.flow_logs.arn # S3 veut l'ARN du bucket, pas son nom

  max_aggregation_interval = 60 # une ligne par minute au lieu de 10 : on voit le test plus vite

  depends_on = [aws_s3_bucket_policy.flow_logs]
}
