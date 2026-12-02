# A small public HTTP API in front of the Lambda function:
#   GET  /count -> current count
#   POST /count -> add one, return new count

resource "aws_apigatewayv2_api" "visitor_counter" {
  name          = "portfolio-visitor-counter"
  description   = "Visitor counter for the portfolio site (GET reads, POST adds one)"
  protocol_type = "HTTP"

  # CORS: browsers only let pages call an API on another address if the API
  # says so. Allow the live site and the local preview server, nothing else.
  cors_configuration {
    allow_origins = [
      "https://${aws_cloudfront_distribution.site.domain_name}",
      "http://localhost:8000",
    ]
    allow_methods = ["GET", "POST"]
    allow_headers = ["content-type"]
    max_age       = 3600
  }
}

resource "aws_apigatewayv2_integration" "visitor_counter" {
  api_id                 = aws_apigatewayv2_api.visitor_counter.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.visitor_counter.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "get_count" {
  api_id    = aws_apigatewayv2_api.visitor_counter.id
  route_key = "GET /count"
  target    = "integrations/${aws_apigatewayv2_integration.visitor_counter.id}"
}

resource "aws_apigatewayv2_route" "post_count" {
  api_id    = aws_apigatewayv2_api.visitor_counter.id
  route_key = "POST /count"
  target    = "integrations/${aws_apigatewayv2_integration.visitor_counter.id}"
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.visitor_counter.id
  name        = "$default"
  auto_deploy = true

  # Rate limit: caps how hard anyone can hammer the API (and the bill).
  default_route_settings {
    throttling_burst_limit = 20
    throttling_rate_limit  = 10
  }
}

# Allow API Gateway (only this API) to call the function.
resource "aws_lambda_permission" "api_gateway" {
  statement_id  = "AllowApiGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.visitor_counter.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.visitor_counter.execution_arn}/*/*/count"
}
