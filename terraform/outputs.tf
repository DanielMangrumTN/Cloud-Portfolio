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

output "alerts_topic_arn" {
  description = "SNS topic the alarms send to; subscribe your email to it once."
  value       = aws_sns_topic.alerts.arn
}

output "dashboard_url" {
  description = "CloudWatch dashboard for the site."
  value       = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards/dashboard/${aws_cloudwatch_dashboard.portfolio.dashboard_name}"
}

output "cloudfront_distribution_id" {
  description = "Distribution ID, used for cache invalidations."
  value       = aws_cloudfront_distribution.site.id
}
