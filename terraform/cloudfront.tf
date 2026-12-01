# CloudFront serves the site worldwide over HTTPS and is the only thing
# allowed to read the private bucket.

locals {
  # Names CloudFront's setup wizard generated when this was built by hand.
  # Kept as-is so importing them doesn't force changes.
  s3_origin_id = "${aws_s3_bucket.site.bucket_regional_domain_name}-mx5axpfcksw"
}

# AWS's ready-made "CachingOptimized" policy: long caching, gzip/brotli.
data "aws_cloudfront_cache_policy" "caching_optimized" {
  name = "Managed-CachingOptimized"
}

# Origin Access Control: CloudFront signs its requests to S3, and the bucket
# policy only accepts signed requests from this distribution.
resource "aws_cloudfront_origin_access_control" "site" {
  name                              = "oac-danielmangrum-portfolio-site.s3.us-east-2.amazon-mx5azi387he"
  description                       = "Created by CloudFront"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "site" {
  enabled             = true
  is_ipv6_enabled     = true
  http_version        = "http2"
  default_root_object = "index.html"
  price_class         = "PriceClass_All"

  origin {
    origin_id                = local.s3_origin_id
    domain_name              = aws_s3_bucket.site.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.site.id
  }

  default_cache_behavior {
    target_origin_id       = local.s3_origin_id
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    cache_policy_id        = data.aws_cloudfront_cache_policy.caching_optimized.id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  # The free *.cloudfront.net certificate. A custom domain will swap this for
  # an ACM certificate later.
  viewer_certificate {
    cloudfront_default_certificate = true
  }

  tags = {
    Name = "portfolio-site"
  }
}
