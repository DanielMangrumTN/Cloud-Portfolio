# These resources were first built by hand in Phase 2. Import blocks tell
# Terraform to adopt them instead of creating duplicates. After the first
# successful `terraform apply`, Terraform tracks them in state and these
# blocks have no further effect (they can be kept as a record or removed).

import {
  to = aws_s3_bucket.site
  id = "danielmangrum-portfolio-site"
}

import {
  to = aws_s3_bucket_ownership_controls.site
  id = "danielmangrum-portfolio-site"
}

import {
  to = aws_s3_bucket_public_access_block.site
  id = "danielmangrum-portfolio-site"
}

import {
  to = aws_s3_bucket_versioning.site
  id = "danielmangrum-portfolio-site"
}

import {
  to = aws_s3_bucket_server_side_encryption_configuration.site
  id = "danielmangrum-portfolio-site"
}

import {
  to = aws_s3_bucket_policy.site
  id = "danielmangrum-portfolio-site"
}

import {
  to = aws_cloudfront_origin_access_control.site
  id = "EM5I71YZR5NQM"
}

import {
  to = aws_cloudfront_distribution.site
  id = "E806OIF963LCB"
}
