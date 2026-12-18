# AWS Backup, une sauvegarde planifiée de la table (en plus de PITR).
#
#   plan (quand ?) + selection (quoi ?) ──(AWS Backup, avec un rôle IAM)──▶ vault (où ?)

# --- 1. Le coffre ---
resource "aws_backup_vault" "this" {
  name          = "sport-events-platform"
  force_destroy = true # dev uniquement : sinon un coffre non vide bloque le destroy
}

# --- 2. L'agenda ---
resource "aws_backup_plan" "daily" {
  name = "sport-events-platform-daily"

  rule {
    rule_name         = "tous-les-jours"
    target_vault_name = aws_backup_vault.this.name
    schedule          = "cron(0 3 * * ? *)" # tous les jours à 3h UTC

    lifecycle {
      delete_after = 7 # jours
    }
  }
}

# --- 3. Le rôle qu'AWS Backup endosse ---
data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "backup_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["backup.amazonaws.com"]
    }
    condition { # protection contre le « confused deputy »
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "backup" {
  name_prefix        = "sport-events-platform-backup-"
  assume_role_policy = data.aws_iam_policy_document.backup_trust.json
}

resource "aws_iam_role_policy_attachment" "backup" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

# --- 4. Ce qu'on sauvegarde ---
resource "aws_backup_selection" "activities" {
  name         = "table-activities"
  plan_id      = aws_backup_plan.daily.id
  iam_role_arn = aws_iam_role.backup.arn
  resources    = [aws_dynamodb_table.activities.arn]
}
