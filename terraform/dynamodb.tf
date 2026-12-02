# One small table holding a single item: { id = "visitors", count = N }.
# On-demand billing means no fixed cost; at a portfolio's traffic it stays
# inside the DynamoDB free tier.

resource "aws_dynamodb_table" "visitor_count" {
  name         = "portfolio-visitor-count"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "id"

  attribute {
    name = "id"
    type = "S"
  }

  # Lets you restore the table to any second in the last 35 days.
  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled = true
  }
}
