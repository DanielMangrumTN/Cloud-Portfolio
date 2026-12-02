output "site_url" {
  description = "Public HTTPS address of the site."
  value       = "https://${aws_cloudfront_distribution.site.domain_name}"
}

output "site_bucket" {
  description = "Bucket to upload site files to (aws s3 sync site/ s3://<this>)."
  value       = aws_s3_bucket.site.bucket
}

output "counter_api_url" {
  description = "Visitor counter endpoint; goes in site/js/config.js."
  value       = "${aws_apigatewayv2_stage.default.invoke_url}count"
}

output "cloudfront_distribution_id" {
  description = "Distribution ID, used for cache invalidations."
  value       = aws_cloudfront_distribution.site.id
}
