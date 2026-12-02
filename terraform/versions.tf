# Terraform and provider versions, plus where Terraform keeps its state.
#
# State is Terraform's record of what it has built. It lives in a private,
# versioned S3 bucket (created once by hand, since Terraform can't store its
# state in a bucket it hasn't made yet). `use_lockfile` stops two runs from
# changing things at the same time.

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    # Zips the Lambda function's code for upload.
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
  }

  backend "s3" {
    bucket       = "danielmangrum-portfolio-tfstate"
    key          = "portfolio/terraform.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true
  }
}
