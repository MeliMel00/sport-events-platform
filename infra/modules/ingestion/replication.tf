# M9 : chaque CSV déposé dans le bucket d'import est recopié dans une 2e région (Cross-Region Replication).
#
#   eu-west-3 : bucket imports ──(S3, avec un rôle IAM)──▶ eu-west-1 : bucket imports_replica

# --- 1. Le bucket de secours ---
resource "aws_s3_bucket" "imports_replica" {
  region        = "eu-west-1" # ① le code de la région Irlande
  bucket_prefix = "training-events-replica-"
  force_destroy = true # dev uniquement
}

resource "aws_s3_bucket_public_access_block" "imports_replica" {
  region                  = aws_s3_bucket.imports_replica.region
  bucket                  = aws_s3_bucket.imports_replica.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "imports_replica" {
  region = aws_s3_bucket.imports_replica.region
  bucket = aws_s3_bucket.imports_replica.id

  rule {
    id     = "supprimer-vieux-csv"
    status = "Enabled"
    filter {}

    expiration {
      days = 30
    }
    noncurrent_version_expiration {
      noncurrent_days = 7
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }

  depends_on = [aws_s3_bucket_versioning.imports_replica]
}

# --- 2. Le versioning, obligatoire des DEUX côtés ---
resource "aws_s3_bucket_versioning" "imports" {
  bucket = aws_s3_bucket.imports.id
  versioning_configuration {
    status = "Enabled" # ② "Enabled" ou "Suspended" ?
  }
}

resource "aws_s3_bucket_versioning" "imports_replica" {
  region = aws_s3_bucket.imports_replica.region
  bucket = aws_s3_bucket.imports_replica.id
  versioning_configuration {
    status = "Enabled" # ② pareil
  }
}

# --- 3. Le rôle que S3 endosse pour copier ---
data "aws_iam_policy_document" "replication_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["s3.amazonaws.com"] # ③ quel service fait la copie ?
    }
    condition { # confused deputy, comme au M4
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "replication" {
  name_prefix        = "training-events-s3-repl-"
  assume_role_policy = data.aws_iam_policy_document.replication_trust.json
}

data "aws_iam_policy_document" "replication" {
  statement { # lire la configuration et la liste du bucket d'origine
    actions   = ["s3:GetReplicationConfiguration", "s3:ListBucket"]
    resources = [aws_s3_bucket.imports.arn]
  }

  statement { # LIRE les fichiers à copier
    actions = [
      "s3:GetObjectVersionForReplication",
      "s3:GetObjectVersionAcl",
      "s3:GetObjectVersionTagging",
    ]
    resources = ["${aws_s3_bucket.imports.arn}/*"] # ④ dans quel bucket on LIT : imports ou imports_replica ?
  }

  statement { # ÉCRIRE la copie
    actions   = ["s3:ReplicateObject", "s3:ReplicateTags"]
    resources = ["${aws_s3_bucket.imports_replica.arn}/*"] # ⑤ dans quel bucket on ÉCRIT ?
  }
}

resource "aws_iam_role_policy" "replication" {
  name   = "replicate-imports"
  role   = aws_iam_role.replication.id
  policy = data.aws_iam_policy_document.replication.json
}

# --- 4. La règle, posée sur le bucket d'ORIGINE ---
resource "aws_s3_bucket_replication_configuration" "imports" {
  bucket = aws_s3_bucket.imports.id
  role   = aws_iam_role.replication.arn

  rule {
    id     = "vers-irlande"
    status = "Enabled"
    filter {} # tous les fichiers

    # Un fichier supprimé dans l'original : faut-il aussi le cacher dans la copie ?
    delete_marker_replication {
      status = "Disabled" # ⑥ "Enabled" ou "Disabled" ? Pense à une suppression par erreur
    }

    destination {
      bucket = aws_s3_bucket.imports_replica.arn
    }
  }

  # Le versioning doit être actif des deux côtés AVANT la règle
  depends_on = [aws_s3_bucket_versioning.imports, aws_s3_bucket_versioning.imports_replica]
}
