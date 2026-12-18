variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  description = "Où tournent les tâches"
  type        = list(string)
}

variable "public_subnet_ids" {
  description = "Où se place l'ALB (partie 4)"
  type        = list(string)
}

variable "table_name" {
  type = string
}

variable "table_arn" {
  type = string
}

variable "image_tag" {
  description = "Le tag de l'image poussée par GitHub Actions (le SHA du commit)"
  type        = string
}
