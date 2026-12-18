# La table des activités : une ligne par activité, identifiée par son id
resource "aws_dynamodb_table" "activities" {
  name             = "training-events-activities"
  billing_mode     = "PAY_PER_REQUEST" # payer à la requête, sans capacité réservée
  hash_key         = "id"              # le nom de la clé de partition
  stream_enabled   = true
  stream_view_type = "NEW_IMAGE"

  attribute {
    name = "id"
    type = "S" # S = chaîne, N = nombre, B = binaire
  }

  # M9 : PITR, pour restaurer la table à n'importe quelle seconde passée
  point_in_time_recovery {
    enabled                 = true # ① activé ou pas ?
    recovery_period_in_days = 1    # ② jusqu'où revenir en arrière : de 1 à 35 jours (labo détruit dans la séance)
  }
}