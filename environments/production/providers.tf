provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = "afluem"
      Deployment  = var.name
      Environment = "production"
      ManagedBy   = "terraform"
      Repository  = "afluem/afluem-terraform"
    }
  }
}
