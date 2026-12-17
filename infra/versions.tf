terraform {
  required_version = ">= 1.10"

  # État partagé entre ton PC et GitHub Actions. Le bucket est créé à part (jamais détruit)
  # et son nom est passé à l'init : terraform init -backend-config="bucket=..."
  backend "s3" {
    key          = "training-events/terraform.tfstate"
    region       = "eu-west-3"
    use_lockfile = true # verrou natif dans S3, sans DynamoDB
    encrypt      = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}