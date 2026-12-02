# ============================================================
# Monitoring: alarms that email when the visitor counter breaks,
# plus a dashboard showing traffic and health at a glance.
#
# Alarms live in us-east-2 next to the Lambda and API. (CloudFront's own
# metrics only exist in us-east-1, where the organization policy blocks
# creating alarms, so the site itself is watched by the free uptime-check
# workflow in .github/workflows/uptime.yml instead.)
#
# The email subscription to the SNS topic is added once by hand (see the
# README), so the address never appears in this public repository.
# ============================================================

resource "aws_sns_topic" "alerts" {
  name = "portfolio-alerts"
}

locals {
  lambda_name = aws_lambda_function.visitor_counter.function_name
  api_id      = aws_apigatewayv2_api.visitor_counter.id
}

# Any error inside the function (an exception, DynamoDB failure, timeout).
resource "aws_cloudwatch_metric_alarm" "lambda_errors" {
  alarm_name          = "portfolio-visitor-counter-errors"
  alarm_description   = "The visitor counter Lambda failed at least once in 5 minutes."
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = local.lambda_name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching" # no traffic is not a problem
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# Lambda refused to run because of concurrency limits.
resource "aws_cloudwatch_metric_alarm" "lambda_throttles" {
  alarm_name          = "portfolio-visitor-counter-throttles"
  alarm_description   = "The visitor counter Lambda was throttled in the last 5 minutes."
  namespace           = "AWS/Lambda"
  metric_name         = "Throttles"
  dimensions          = { FunctionName = local.lambda_name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# Slow responses: the function's timeout is 5 seconds; warn well before that.
resource "aws_cloudwatch_metric_alarm" "lambda_slow" {
  alarm_name          = "portfolio-visitor-counter-slow"
  alarm_description   = "Visitor counter responses averaged over 2 seconds for 15 minutes."
  namespace           = "AWS/Lambda"
  metric_name         = "Duration"
  dimensions          = { FunctionName = local.lambda_name }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  threshold           = 2000
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# The API itself returned server errors (5xx) to visitors.
resource "aws_cloudwatch_metric_alarm" "api_5xx" {
  alarm_name          = "portfolio-visitor-api-5xx"
  alarm_description   = "The visitor counter API returned 5xx errors in the last 5 minutes."
  namespace           = "AWS/ApiGateway"
  metric_name         = "5xx"
  dimensions          = { ApiId = local.api_id }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# One page showing the whole system. CloudWatch includes 3 dashboards free.
resource "aws_cloudwatch_dashboard" "portfolio" {
  dashboard_name = "portfolio-site"

  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6
        properties = {
          title   = "Site requests (CloudFront)"
          region  = "us-east-1" # CloudFront metrics are always in us-east-1
          stat    = "Sum"
          period  = 3600
          metrics = [["AWS/CloudFront", "Requests", "DistributionId", aws_cloudfront_distribution.site.id, "Region", "Global"]]
        }
      },
      {
        type = "metric", x = 12, y = 0, width = 12, height = 6
        properties = {
          title  = "Site error rates % (CloudFront)"
          region = "us-east-1"
          stat   = "Average"
          period = 3600
          metrics = [
            ["AWS/CloudFront", "4xxErrorRate", "DistributionId", aws_cloudfront_distribution.site.id, "Region", "Global"],
            ["AWS/CloudFront", "5xxErrorRate", "DistributionId", aws_cloudfront_distribution.site.id, "Region", "Global"],
          ]
        }
      },
      {
        type = "metric", x = 0, y = 6, width = 12, height = 6
        properties = {
          title  = "Visitor counter: calls and errors (Lambda)"
          region = var.aws_region
          stat   = "Sum"
          period = 3600
          metrics = [
            ["AWS/Lambda", "Invocations", "FunctionName", local.lambda_name],
            ["AWS/Lambda", "Errors", "FunctionName", local.lambda_name],
            ["AWS/Lambda", "Throttles", "FunctionName", local.lambda_name],
          ]
        }
      },
      {
        type = "metric", x = 12, y = 6, width = 12, height = 6
        properties = {
          title   = "Visitor counter: response time ms (Lambda)"
          region  = var.aws_region
          period  = 3600
          metrics = [["AWS/Lambda", "Duration", "FunctionName", local.lambda_name, { stat = "Average" }]]
        }
      },
      {
        type = "alarm", x = 0, y = 12, width = 24, height = 3
        properties = {
          title = "Alarms"
          alarms = [
            aws_cloudwatch_metric_alarm.lambda_errors.arn,
            aws_cloudwatch_metric_alarm.lambda_throttles.arn,
            aws_cloudwatch_metric_alarm.lambda_slow.arn,
            aws_cloudwatch_metric_alarm.api_5xx.arn,
          ]
        }
      },
    ]
  })
}
