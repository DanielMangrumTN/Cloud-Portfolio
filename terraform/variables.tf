variable "aws_region" {
  description = "Region for regional resources (S3, and later Lambda and DynamoDB)."
  type        = string
  default     = "us-east-2"
}

variable "site_bucket_name" {
  description = "Name of the private S3 bucket that holds the website files."
  type        = string
  default     = "danielmangrum-portfolio-site"
}
