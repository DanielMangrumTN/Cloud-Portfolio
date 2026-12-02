# ============================================================
# Bootstrap: lets GitHub Actions deploy to AWS without stored keys.
#
# This is a separate Terraform stack from ../terraform on purpose. The
# pipeline can change the main stack, but it can never edit its own
# permissions here; only an admin running this stack locally can.
#
#   cd bootstrap
#   terraform init
#   terraform apply
# ============================================================

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "danielmangrum-portfolio-tfstate"
    key          = "bootstrap/terraform.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-2"

  default_tags {
    tags = {
      Project   = "cloud-portfolio"
      ManagedBy = "terraform"
      Repo      = "github.com/DanielMangrumTN/Cloud-Portfolio"
    }
  }
}

locals {
  # GitHub's OIDC "sub" claim identifies the repo as owner@ownerId/repo@repoId.
  # The numeric IDs never change, so a deleted-and-recreated repo (or a new
  # owner of the same name) can't match this trust policy.
  github_repo  = "DanielMangrumTN@348611233/Cloud-Portfolio@1466130864"
  region       = "us-east-2"
  account_id   = data.aws_caller_identity.current.account_id
  site_bucket  = "danielmangrum-portfolio-site"
  state_bucket = "danielmangrum-portfolio-tfstate"
  name_prefix  = "portfolio-"
}

data "aws_caller_identity" "current" {}

# ---------- 1. Trust GitHub's identity service ----------
# GitHub Actions can get a short-lived signed token saying "I am a workflow
# in repo X, on branch Y". AWS checks that signature against this provider.

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

# ---------- 2. Plan role: pull requests, read-only ----------

data "aws_iam_policy_document" "trust_pull_requests" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Only pull requests in this one repository.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${local.github_repo}:pull_request"]
    }
  }
}

resource "aws_iam_role" "github_plan" {
  name                 = "github-actions-portfolio-plan"
  description          = "GitHub Actions: terraform plan on pull requests (read-only)"
  assume_role_policy   = data.aws_iam_policy_document.trust_pull_requests.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "github_plan_read_only" {
  role       = aws_iam_role.github_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# ---------- 3. Deploy role: pushes to main only ----------

data "aws_iam_policy_document" "trust_main_branch" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Only workflows running on the main branch of this one repository.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${local.github_repo}:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "github_deploy" {
  name                 = "github-actions-portfolio-deploy"
  description          = "GitHub Actions: terraform apply and site upload from main"
  assume_role_policy   = data.aws_iam_policy_document.trust_main_branch.json
  max_session_duration = 3600
}

# Least privilege: each statement is limited to this project's resources.
data "aws_iam_policy_document" "deploy" {
  statement {
    sid       = "TerraformState"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${local.state_bucket}"]
  }

  statement {
    sid       = "TerraformStateObjects"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::${local.state_bucket}/portfolio/*"]
  }

  statement {
    sid     = "SiteBucket"
    actions = ["s3:*"]
    resources = [
      "arn:aws:s3:::${local.site_bucket}",
      "arn:aws:s3:::${local.site_bucket}/*",
    ]
  }

  statement {
    sid     = "CloudFront"
    actions = ["cloudfront:*"]
    resources = [
      "arn:aws:cloudfront::${local.account_id}:distribution/*",
      "arn:aws:cloudfront::${local.account_id}:origin-access-control/*",
    ]
  }

  statement {
    sid = "CloudFrontRead"
    actions = [
      "cloudfront:GetCachePolicy",
      "cloudfront:ListCachePolicies",
      "cloudfront:ListDistributions",
      "cloudfront:ListOriginAccessControls",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "CounterTable"
    actions   = ["dynamodb:*"]
    resources = ["arn:aws:dynamodb:${local.region}:${local.account_id}:table/${local.name_prefix}*"]
  }

  statement {
    sid       = "CounterFunction"
    actions   = ["lambda:*"]
    resources = ["arn:aws:lambda:${local.region}:${local.account_id}:function:${local.name_prefix}*"]
  }

  statement {
    sid       = "CounterApi"
    actions   = ["apigateway:*"]
    resources = ["arn:aws:apigateway:${local.region}::/*"]
  }

  statement {
    sid     = "CounterLogs"
    actions = ["logs:*"]
    resources = [
      "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/lambda/${local.name_prefix}*",
      "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/lambda/${local.name_prefix}*:*",
    ]
  }

  statement {
    sid       = "LogsRead"
    actions   = ["logs:DescribeLogGroups", "logs:ListTagsForResource"]
    resources = ["*"]
  }

  # Monitoring (Phase 6): the project's alarms, dashboard and alert topic.
  statement {
    sid = "Alarms"
    actions = [
      "cloudwatch:PutMetricAlarm",
      "cloudwatch:DeleteAlarms",
      "cloudwatch:TagResource",
      "cloudwatch:UntagResource",
      "cloudwatch:ListTagsForResource",
    ]
    resources = ["arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:${local.name_prefix}*"]
  }

  statement {
    sid       = "Dashboard"
    actions   = ["cloudwatch:PutDashboard", "cloudwatch:GetDashboard", "cloudwatch:DeleteDashboards"]
    resources = ["arn:aws:cloudwatch::${local.account_id}:dashboard/${local.name_prefix}*"]
  }

  statement {
    sid       = "MonitoringRead"
    actions   = ["cloudwatch:DescribeAlarms", "cloudwatch:ListDashboards"]
    resources = ["*"]
  }

  statement {
    sid       = "AlertTopic"
    actions   = ["sns:*"]
    resources = ["arn:aws:sns:${local.region}:${local.account_id}:${local.name_prefix}*"]
  }

  # The Lambda's own role: the pipeline may manage it and hand it to Lambda,
  # but cannot touch any other role (including its own).
  statement {
    sid = "CounterLambdaRole"
    actions = [
      "iam:CreateRole",
      "iam:DeleteRole",
      "iam:GetRole",
      "iam:UpdateRole",
      "iam:UpdateAssumeRolePolicy",
      "iam:TagRole",
      "iam:UntagRole",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies",
      "iam:GetRolePolicy",
      "iam:PutRolePolicy",
      "iam:DeleteRolePolicy",
      "iam:ListInstanceProfilesForRole",
      "iam:PassRole",
    ]
    resources = ["arn:aws:iam::${local.account_id}:role/${local.name_prefix}*"]
  }
}

resource "aws_iam_role_policy" "github_deploy" {
  name   = "portfolio-deploy"
  role   = aws_iam_role.github_deploy.id
  policy = data.aws_iam_policy_document.deploy.json
}

# ---------- Outputs: paste these into GitHub repo variables ----------

output "plan_role_arn" {
  value = aws_iam_role.github_plan.arn
}

output "deploy_role_arn" {
  value = aws_iam_role.github_deploy.arn
}
