# La table des activités : une ligne par activité, identifiée par son id
resource "aws_dynamodb_table" "activities" {
  name         = "training-events-activities"
  billing_mode = "PAY_PER_REQUEST" # payer à la requête, sans capacité réservée
  hash_key     = "id"              # le nom de la clé de partition

  attribute {
    name = "id"
    type = "S" # S = chaîne, N = nombre, B = binaire
  }
}