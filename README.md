# Cloud Portfolio

[![CI/CD](https://github.com/DanielMangrumTN/Cloud-Portfolio/actions/workflows/deploy.yml/badge.svg)](https://github.com/DanielMangrumTN/Cloud-Portfolio/actions/workflows/deploy.yml)

My cloud engineering portfolio: a static website hosted on AWS that lists the projects I build during my WGU Cloud Computing degree and on my own.

**Live site: <https://d1aijmxc55xzc.cloudfront.net>**

The site is also a project in its own right. When finished, it will be:

- **Hosted** in a private Amazon S3 bucket, served through CloudFront with HTTPS ✅
- **Counting visitors** with a serverless backend: API Gateway → Lambda (Python) → DynamoDB ✅
- **Defined as code** with Terraform ✅
- **Deployed automatically** with GitHub Actions, connecting to AWS through OIDC (no stored access keys) ✅

## Progress

| Phase | What | Status |
|---|---|---|
| 0 | Accounts, tools, AWS security baseline | ✅ Done |
| 1 | Build the site locally | ✅ Done |
| 2 | Host it on AWS by hand (learning pass) | ✅ Done |
| 3 | Rebuild the infrastructure with Terraform | ✅ Done |
| 4 | Visitor counter (Lambda + DynamoDB) with tests | ✅ Done |
| 5 | CI/CD with GitHub Actions + OIDC | ✅ Done |
| 6 | Monitoring, diagram, write-up | ✅ Done |

## Project layout

```
site/                  ← everything that gets uploaded to S3
  index.html           One page: profile sidebar + About / Resume / Projects / Contact tabs
  css/styles.css       All styling (dark theme, light-blue accent; colors are variables at the top)
  js/main.js           Tabs, project cards and filters, skill bars, visitor counter
  js/config.js         Site settings (visitor counter API address)
  data/projects.json   ← the list of projects
  writeups/            Project write-up pages, linked from each project card
backend/
  visitor_counter/app.py   Lambda function: GET reads the count, POST adds one
  tests/test_app.py        pytest tests (use a fake table; no AWS needed)
  requirements-dev.txt     pytest + boto3 for local development
terraform/             ← all AWS infrastructure, as code
  versions.tf          Terraform/provider versions and the S3 state backend
  providers.tf         AWS provider (us-east-2) and tags applied to everything
  s3.tf                Private site bucket, its security settings and policy
  cloudfront.tf        CloudFront distribution and Origin Access Control
  dynamodb.tf          Visitor count table (on-demand, encrypted, point-in-time recovery)
  lambda.tf            Counter function, least-privilege IAM role, 14-day log retention
  api.tf               HTTP API with CORS locked to the site and rate limiting
  monitoring.tf        CloudWatch alarms, dashboard and the SNS alert topic
  imports.tf           Adopts the resources first built by hand in Phase 2
  outputs.tf           Site URL, bucket name, distribution ID, counter API URL
bootstrap/main.tf      ← GitHub OIDC provider + CI roles (applied by an admin, never by CI)
.github/workflows/
  deploy.yml           CI/CD: test, plan on pull requests, deploy on main
  uptime.yml           Hourly outside-in check of the site and API
```

## Run it locally

The Projects page loads `projects.json` with JavaScript, which browsers block when you open the HTML file directly. Serve the folder with Python's built-in web server instead:

```bash
python -m http.server 8000 --directory site
```

Then open <http://localhost:8000>. Press `Ctrl+C` in the terminal to stop the server.

## Adding a project

Add an entry to `site/data/projects.json`:

```json
{
  "id": "url-shortener",
  "title": "Serverless URL Shortener",
  "date": "2027-01",
  "source": "WGU",
  "status": "Completed",
  "summary": "One or two sentences: what it does and how it's built.",
  "tech": ["API Gateway", "Lambda", "DynamoDB", "Python"],
  "links": { "repo": "https://github.com/...", "live": "", "writeup": "" }
}
```

- `source` is `WGU` or `Personal` (this drives the filter buttons).
- `status` is `In progress` or `Completed`.
- `date` is `YYYY-MM`; projects are sorted newest first.
- Leave a link as `""` to hide it.
- Optional: add `"image": "images/url-shortener.png"` (put the file in `site/images/`) to show a screenshot instead of the cloud icon.

Technology filter buttons are created automatically from the `tech` lists.

## Architecture

```mermaid
flowchart LR
    visitor([Visitor's browser])

    subgraph edge["Global edge"]
        cf["CloudFront<br/>HTTPS, caching"]
    end

    subgraph ohio["AWS us-east-2 (Ohio)"]
        s3[("S3 bucket<br/>private site files")]
        api["API Gateway<br/>HTTP API, rate limited"]
        fn["Lambda<br/>Python 3.13"]
        db[("DynamoDB<br/>visitor count")]
        cw["CloudWatch<br/>alarms + dashboard"]
        sns["SNS topic<br/>email alerts"]
    end

    subgraph github["GitHub"]
        repo["Repository"]
        ci["Actions: CI/CD<br/>test → plan → apply → upload"]
        up["Actions: hourly<br/>uptime check"]
    end

    visitor -- "HTTPS" --> cf
    cf -- "Origin Access Control" --> s3
    visitor -- "GET/POST /count" --> api --> fn --> db
    fn -. "metrics" .-> cw
    api -. "metrics" .-> cw
    cw -- "alarm" --> sns
    repo --> ci
    ci -- "OIDC, temporary credentials" --> ohio
    ci -- "invalidate cache" --> cf
    up -. "checks site + API" .-> cf
    up -. " " .-> api
```

## How it's hosted

| Piece | Details |
|---|---|
| S3 bucket | `danielmangrum-portfolio-site` in **us-east-2**. All public access blocked, versioning on, SSE-S3 encryption. |
| CloudFront | Distribution `E806OIF963LCB`. HTTP redirects to HTTPS, default root object `index.html`. |
| Bucket policy | Allows `s3:GetObject` only to the CloudFront service, and only for this distribution (`AWS:SourceArn` condition). Opening the bucket URL directly returns 403. |
| Visitor counter | HTTP API → Lambda (Python 3.13) → DynamoDB, all in us-east-2. The page POSTs once per browser session (adds one) and GETs after that, so refreshes don't inflate the count. CORS only allows the live site and `localhost:8000`; the API is rate limited to 10 requests/second (burst 20). The Lambda role can only read/update that one table and write its own logs. |

### Testing the backend

```bash
python -m venv .venv
```
```bash
.venv\Scripts\python -m pip install -r backend\requirements-dev.txt
```
```bash
.venv\Scripts\python -m pytest backend -v
```

The tests replace DynamoDB with a small fake table, so they run in under a second without touching AWS.

### Changing the infrastructure (Terraform)

Everything above is defined in `terraform/`. Terraform's state (its record of what exists) is stored in a separate private, versioned bucket, `danielmangrum-portfolio-tfstate`, with S3 native locking so two runs can't collide. That bucket was created by hand once, because Terraform can't keep its state in a bucket it hasn't created yet.

```bash
cd terraform
```
```bash
terraform init
```
```bash
terraform plan
```
```bash
terraform apply
```

`plan` previews changes without making any; `apply` makes them after you confirm.

## Monitoring

| What | How | Cost |
|---|---|---|
| Visitor counter errors, throttles, slow responses | CloudWatch alarms on the Lambda (`portfolio-visitor-counter-*`) | Free tier (10 alarms) |
| API server errors (5xx) | CloudWatch alarm on API Gateway (`portfolio-visitor-api-5xx`) | Free tier |
| Alerts | Alarms notify the `portfolio-alerts` SNS topic, which emails me when an alarm fires and again when it recovers | Free tier |
| Site and API reachable from outside AWS | `.github/workflows/uptime.yml` runs every hour: loads the page, the project data, checks the HTTP→HTTPS redirect, and calls the API (GET only, so it doesn't change the count). A failed run emails me through GitHub. | Free |
| Everything at a glance | CloudWatch dashboard `portfolio-site`: CloudFront requests and error rates, Lambda calls, errors and response time, alarm status | Free (3 dashboards included) |

**Why the site itself is watched from GitHub, not CloudWatch:** CloudFront publishes its metrics only in us-east-1, and the organization's guardrail policy doesn't allow creating alarms there. The dashboard can still *display* those metrics; the uptime workflow covers alerting.

**Email subscription:** the SNS topic is in Terraform, but the email subscription was added once by hand so the address isn't in this public repository:

```bash
aws sns subscribe --topic-arn <alerts_topic_arn output> --protocol email --notification-endpoint you@example.com
```

AWS then sends a confirmation email; alerts start after the link in it is clicked.

## Deploying: CI/CD with GitHub Actions

Deploying is `git push`. The workflow in `.github/workflows/deploy.yml` does the rest:

| Event | What runs |
|---|---|
| Pull request to `main` | Backend tests → `terraform fmt` check, `validate`, and `plan`. The plan appears in the run's summary, and nothing is changed. |
| Push to `main` | Backend tests → `terraform apply` → upload `site/` to S3 → CloudFront invalidation |
| Manual ("Run workflow" button) | Same as a push to `main` |

### How GitHub signs in to AWS (OIDC, no stored keys)

GitHub gives each workflow run a short-lived signed token describing where it came from. AWS checks the signature and, if the token matches a role's trust policy, hands back temporary credentials that expire within an hour. No AWS access keys exist anywhere in GitHub.

| Role | Who can use it | What it can do |
|---|---|---|
| `github-actions-portfolio-plan` | Pull requests in this repo only | Read-only (`ReadOnlyAccess`) |
| `github-actions-portfolio-deploy` | The `main` branch of this repo only | Only this project's resources: the site bucket, Terraform state, CloudFront, and `portfolio-*` tables, functions, logs and Lambda role, plus the API |

The OIDC provider and both roles live in a separate Terraform stack, `bootstrap/`, which only an admin applies from their own machine. So the pipeline can deploy the site but can never widen its own permissions.

Role ARNs are stored as repository **variables** (`AWS_PLAN_ROLE_ARN`, `AWS_DEPLOY_ROLE_ARN`), not secrets; they aren't sensitive on their own.

### Caching

Site files are uploaded with `Cache-Control: public, max-age=0, s-maxage=86400, must-revalidate`. CloudFront caches them for a day (`s-maxage`), browsers check for a newer version on every visit (`max-age=0`), and every deploy ends with an invalidation so changes show up right away.

## Notes and lessons learned

- **The account sits inside an AWS Organization with guardrail policies.** My working account is a member of an organization, and service control policies (SCPs) attached at the root override even AdministratorAccess. Reading them explained several "access denied" errors:
  - **Identity Center:** member accounts may not create their own instance (`sso:CreateInstance` is denied). I used an IAM admin user with MFA instead, and connected the CLI with `aws login`, which issues temporary credentials, so no long-lived access keys are stored on my machine.
  - **Region restriction:** in us-east-1 only global services are allowed (IAM, CloudFront, ACM, Route 53, billing). Regular services such as S3, Lambda and DynamoDB must run in **us-east-2**, so that is the workload region. CloudFront can serve from a bucket in any region, so visitors see no difference.
- **Missing default root object.** The site's root URL returned 403 "Access Denied" while `/index.html` worked. CloudFront didn't know which file to serve for `/` until the default root object was set to `index.html`.
- **Cost check on the firewall.** The CloudFront setup wizard attached an AWS WAF web ACL with three managed rule groups. The flat-rate Free plan wasn't available to this account, so the WAF would have cost roughly $8/month. For a static site with no forms, logins or API, I detached and deleted it. CloudFront still includes AWS Shield Standard DDoS protection. I'll revisit WAF when the visitor-counter API exists.
- **Importing instead of rebuilding.** Rather than deleting the hand-built resources and recreating them, I wrote Terraform code to match them and used `import` blocks so Terraform adopted the existing bucket, policy and distribution. The site URL stayed the same and there was no downtime. The first plan showed 8 imports, 0 creates and 0 destroys; the only changes were project tags and the bucket policy rewritten in Terraform's format with the same meaning. A follow-up `terraform plan` reported no differences.
- **Browsers kept stale JavaScript after a deploy.** After uploading the counter code and invalidating CloudFront, the live site was correct, but a browser that had visited before kept running its cached copy of the old `config.js`, so the counter never appeared. S3 objects had no `Cache-Control` header, so browsers guessed how long to cache them. Uploading with `max-age=0, s-maxage=86400` fixed it: browsers revalidate every visit (cheap `304 Not Modified` responses), while CloudFront still caches for a day.
- **GitHub's OIDC subject format changed.** The first pipeline run failed with "Not authorized to perform sts:AssumeRoleWithWebIdentity." CloudTrail showed the token's subject was `repo:DanielMangrumTN@348611233/Cloud-Portfolio@1466130864:ref:refs/heads/main`, which includes permanent numeric IDs for the owner and repo, not the `repo:owner/name:...` form most tutorials show. Matching that exact subject fixed it, and it's stricter: a repo recreated under the same name can't match.
- **Same code, different Lambda zip.** Terraform zips the Lambda code and redeploys whenever the zip's hash changes. Windows checks files out with CRLF line endings and Linux with LF, and the two systems set different file permissions in the zip, so local and CI runs would keep redeploying the function back and forth. A `.gitattributes` file forcing LF, plus a fixed `output_file_mode` on the zip, made both builds identical. Verified by a local `terraform plan` showing no changes right after a CI apply.
- **Testing without AWS.** The Lambda's logic takes the table as a parameter, so tests pass in a fake table instead of mocking AWS. That keeps the tests fast, free and independent of credentials, which matters once they run in CI.
