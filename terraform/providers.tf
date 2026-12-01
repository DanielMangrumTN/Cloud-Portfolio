# us-east-2 is the workload region. The organization's guardrail policy only
# allows global services (CloudFront, IAM, ACM, Route 53) in us-east-1.
provider "aws" {
  region = var.aws_region

  # Every resource Terraform creates gets these tags, so it's easy to see
  # what belongs to this project and that it's managed as code.
  default_tags {
    tags = {
      Project   = "cloud-portfolio"
      ManagedBy = "terraform"
      Repo      = "github.com/DanielMangrumTN/Cloud-Portfolio"
    }
  }
}
