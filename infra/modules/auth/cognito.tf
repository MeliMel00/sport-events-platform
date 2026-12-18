# Cognito : qui a le droit d'utiliser le front.
#
#   User pool   = l'annuaire des utilisateurs (e-mail + mot de passe) ; il délivre des jetons (JWT)
#   App client  = une application autorisée à demander ces jetons (ici : le front Angular)
#   Domaine     = la page de connexion hébergée par AWS : notre code ne voit JAMAIS le mot de passe
#
# Le parcours : Angular → page de connexion Cognito → retour sur le site avec un code
#               → Angular échange le code contre des jetons → il appelle l'API avec le jeton.

resource "aws_cognito_user_pool" "users" {
  name                     = "sport-events-platform-users"
  username_attributes      = ["email"] # on se connecte avec son e-mail
  auto_verified_attributes = ["email"]
  deletion_protection      = "INACTIVE" # sinon terraform destroy est refusé

  # Pas d'inscription publique : les comptes sont créés par l'administrateur
  # Site de démo sur Internet : on ne veut pas que n'importe qui crée un compte.
  admin_create_user_config {
    allow_admin_create_user_only = true
  }

  password_policy {
    minimum_length    = 12
    require_lowercase = true
    require_uppercase = true
    require_numbers   = true
    require_symbols   = false
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }
}

# Le nom de la page de connexion doit être unique dans toute la région AWS (tous comptes confondus)
resource "random_id" "domain" {
  byte_length = 4
}

resource "aws_cognito_user_pool_domain" "login" {
  domain                = "sport-events-platform-${random_id.domain.hex}"
  user_pool_id          = aws_cognito_user_pool.users.id
  managed_login_version = 1 # page de connexion "classique", sans configuration de style
}

resource "aws_cognito_user_pool_client" "front" {
  name         = "front-angular"
  user_pool_id = aws_cognito_user_pool.users.id

  # Le code Angular est téléchargé par chaque visiteur : un secret dedans serait lisible par tous.
  generate_secret = false

  # Le flux OAuth : le navigateur reçoit un CODE à usage unique, puis l'échange contre les jetons
  # (avec PKCE, la protection prévue pour les applis sans secret). L'ancien flux qui renvoyait
  # les jetons directement dans l'URL est déconseillé.
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email"]
  supported_identity_providers         = ["COGNITO"]

  # Où Cognito a le droit de renvoyer l'utilisateur après connexion / déconnexion.
  # Toute autre adresse est refusée : sinon un pirate pourrait récupérer le code sur son site.
  callback_urls = ["${var.front_url}/", "http://localhost:4200/"]
  logout_urls   = ["${var.front_url}/", "http://localhost:4200/"]

  explicit_auth_flows           = ["ALLOW_REFRESH_TOKEN_AUTH"] # pas de connexion par mot de passe hors page hébergée
  prevent_user_existence_errors = "ENABLED"                    # ne pas révéler si un e-mail a un compte
}
