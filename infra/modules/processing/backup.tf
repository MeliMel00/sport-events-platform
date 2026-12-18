# M9 : AWS Backup, une sauvegarde planifiée de la table (en plus de PITR).
#
#   plan (quand ?) + selection (quoi ?) ──(AWS Backup, avec un rôle IAM)──▶ vault (où ?)

# --- 1. Le coffre ---
resource "aws_backup_vault" "this" {
  name          = "training-events"
  force_destroy = true # dev uniquement : sinon un coffre non vide bloque le destroy
}

# --- 2. L'agenda ---
resource "aws_backup_plan" "daily" {
  name = "training-events-daily"

  rule {
    rule_name         = "tous-les-jours"
    target_vault_name = aws_backup_vault.this.name
    schedule          = "cron(0 3 * * ? *)" # ① tous les jours à 3h UTC : cron(minutes heures jour mois jour-semaine année)

    lifecycle {
      delete_after = 7 # ② garder chaque sauvegarde 7 jours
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
      identifiers = ["backup.amazonaws.com"] # ③ quel service fait la sauvegarde ?
    }
    condition { # confused deputy, comme au M4
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "backup" {
  name_prefix        = "training-events-backup-"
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
  resources    = [aws_dynamodb_table.activities.arn] # ④ l'ARN de la table : type.nom.attribut (regarde la 1re ligne de table.tf)
}
