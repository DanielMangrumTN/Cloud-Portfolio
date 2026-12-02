# The visitor counter function (code in backend/visitor_counter/app.py).

data "archive_file" "visitor_counter" {
  type        = "zip"
  source_file = "${path.module}/../backend/visitor_counter/app.py"
  output_path = "${path.module}/build/visitor_counter.zip"

  # Same file permissions in the zip on Windows and Linux, so the zip (and
  # its hash) is identical wherever Terraform runs.
  output_file_mode = "0644"
}

# ---------- Permissions (least privilege) ----------

# Lets the Lambda service run the function as this role.
data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "visitor_counter" {
  name               = "portfolio-visitor-counter-lambda"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

# Exactly what the function needs: read and update the one table, and write
# its own logs. Nothing else.
data "aws_iam_policy_document" "visitor_counter" {
  statement {
    sid       = "CounterTable"
    actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem"]
    resources = [aws_dynamodb_table.visitor_count.arn]
  }

  statement {
    sid       = "OwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.visitor_counter.arn}:*"]
  }
}

resource "aws_iam_role_policy" "visitor_counter" {
  name   = "visitor-counter"
  role   = aws_iam_role.visitor_counter.id
  policy = data.aws_iam_policy_document.visitor_counter.json
}

# ---------- Logs ----------

# Created up front so logs don't pile up forever (the default).
resource "aws_cloudwatch_log_group" "visitor_counter" {
  name              = "/aws/lambda/portfolio-visitor-counter"
  retention_in_days = 14
}

# ---------- The function ----------

resource "aws_lambda_function" "visitor_counter" {
  function_name    = "portfolio-visitor-counter"
  role             = aws_iam_role.visitor_counter.arn
  runtime          = "python3.13"
  handler          = "app.lambda_handler"
  filename         = data.archive_file.visitor_counter.output_path
  source_code_hash = data.archive_file.visitor_counter.output_base64sha256
  timeout          = 5
  memory_size      = 128

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.visitor_count.name
    }
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.visitor_counter.name
  }

  depends_on = [aws_iam_role_policy.visitor_counter]
}
