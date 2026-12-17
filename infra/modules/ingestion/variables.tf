variable "src_dir" {
  description = "Dossier dist/ du repo : le code des Lambdas compilé par npm run build"
  type        = string
}

variable "front_url" {
  description = "URL du site : seule origine autorisée par CORS à appeler l'API depuis un navigateur"
  type        = string
}

variable "jwt_issuer" {
  description = "Émetteur des jetons acceptés (le user pool Cognito)"
  type        = string
}

variable "jwt_audience" {
  description = "Audience des jetons acceptés (l'app client Cognito du front)"
  type        = string
}
