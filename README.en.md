# training-events

*[Version française](README.md)*

A **serverless, event-driven** pipeline on AWS with an **Angular** front end. It ingests sports activities (through an API or a Strava CSV export), stores each one exactly once, publishes an event for every new activity, sends a readable email and keeps weekly statistics per sport.

Infrastructure in **Terraform** (one module per stage), code in **TypeScript on Node.js 24**, deployment through **GitHub Actions with OIDC** (no AWS key stored anywhere). Region `eu-west-3`, target cost: ~$0.

The architecture diagram is in the [French README](README.md#architecture).

## Modules

| Module | Services | Role |
| --- | --- | --- |
| `frontend` | S3, CloudFront | Serve the Angular site (private bucket, OAC, HTTPS, security headers) |
| `auth` | Cognito | Accounts, hosted sign-in page, JWT tokens |
| `ingestion` | API Gateway HTTP, SQS, S3, Lambda | Receive an activity (JWT-protected API) or a CSV and put everything in a queue |
| `processing` | Lambda, DynamoDB | Validate and store each activity exactly once |
| `events` | DynamoDB Streams, EventBridge Pipes, EventBridge, SNS, Step Functions | Publish "new activity", notify, compute statistics |
| `monitoring` | CloudWatch, SNS | Alarms and alerts topic |
| `network` | VPC, subnets, gateway and interface endpoints, Flow Logs | 2-AZ VPC without NAT; `process_activity` runs in the VPC and reaches DynamoDB through an endpoint |
| `container` | ECR, ECS Fargate, ALB | `stats_api` API (`/health`, `/stats`): 2 private tasks across 2 AZs behind a public ALB |
| `lambda_function` | IAM, Lambda, CloudWatch Logs | Shared building block: least-privilege role, 7-day logs, X-Ray |

## Design decisions

| Topic | Choice | Why |
| --- | --- | --- |
| Decoupling | API and import write to **SQS**, never straight to the database | Absorb spikes, replay, isolate failures |
| Duplicates | `PutItem` with `attribute_not_exists(id)` | An activity received twice is stored once |
| Partial failures | `ReportBatchItemFailures` | One bad message does not replay the whole batch |
| Publishing | **Stream + Pipe** instead of `PutEvents` in the Lambda | No dual write: the event exists if and only if the row exists |
| Recursive loop | Pipe filter: activity INSERTs only, not `stats#` rows | The state machine writes to the table the Pipe listens to |
| Statistics | Step Functions Standard in **JSONata**, direct DynamoDB integration | No Lambda to maintain; idempotent counter (set of IDs) |
| Validation | At the boundary, strict ISO 8601 dates | Invalid data goes to a DLQ instead of breaking further down |
| Authentication | **Cognito** + **JWT** authorizer; `code` flow + PKCE, client without secret | The front end never sees the password; API Gateway checks the token without a Lambda |
| Front end | Angular on **private S3 + CloudFront (OAC)**, config read from `config.json` at startup | No public bucket, nothing hard-coded |
| Encryption | AWS-managed keys, no customer KMS key | Avoids $1/month per key; SNS unencrypted because an AWS-managed key would block EventBridge and CloudWatch |

## Reliability: nothing fails silently

| Where it can fail | What happens | Who is told |
| --- | --- | --- |
| `process_activity` (reads SQS) | 3 receives, then the queue's **DLQ** | "DLQ not empty" alarm |
| `import_csv` (async S3 invocation) | 2 retries, then an **on-failure destination** | "Import failures" alarm |
| Pipe stream → bus | 3 attempts, then DLQ | `ExecutionFailed` alarm + DLQ |
| EventBridge targets | 1 h of retries, then DLQ | "Events DLQ" alarm |
| State machine | `Retry` on transient DynamoDB errors | `ExecutionsFailed` alarm |

## Security

- One IAM role **per function**, scoped to its resources; `aws:SourceArn` / `aws:SourceAccount` conditions against the *confused deputy* problem
- Site served only through CloudFront (OAC + `AWS:SourceArn`), HTTPS enforced, HSTS and `X-Frame-Options`
- API: Cognito token checked (issuer, audience, signature, expiry), CORS limited to the site, admin-only sign-up
- Private import bucket, **HTTPS required** (`aws:SecureTransport`), CSVs deleted after 30 days
- GitHub → AWS through **OIDC**: short-lived token, role limited to this repository and the `dev` environment (immutable `sub` format against *repojacking*)
- checkov on every pull request; each skipped rule is justified in [`.checkov.yaml`](.checkov.yaml)

## Observability and CI/CD

- Structured JSON logs, API access log, X-Ray traces for the Lambdas and the state machine, 6 CloudWatch alarms
- [`ci.yml`](.github/workflows/ci.yml) on every pull request: types, tests, build, Angular build, `terraform fmt`/`validate`, tflint, checkov, with no AWS access
- [`deploy.yml`](.github/workflows/deploy.yml), manual: `plan`, `apply` or `destroy` through OIDC, then front-end publishing; typed confirmation for `apply`/`destroy`
- Terraform state in S3 (versioned, encrypted, native `use_lockfile`); the state bucket and the OIDC role live **outside** the project so a `destroy` never removes them

## Run and test

```bash
npm ci && npm run check                                      # types, tests, build
gh workflow run deploy.yml -f action=apply -f confirm=apply  # deploy from GitHub
npm test                                                     # local tests, no AWS
gh workflow run deploy.yml -f action=destroy -f confirm=destroy
```

Verified on AWS: Cognito sign-in then an activity saved from the site, 401 without a token, direct bucket access 403, CORS refused for other origins, duplicate ignored, invalid message → DLQ → alarm, invalid CSV → failure queue → alarm, broken state machine → alarm, plain HTTP refused on the bucket, one ECS task stopped → `/health` keeps answering and the service returns to 2 tasks, deleted rows recovered with PITR, CSV replicated to Ireland and kept after the original is deleted, full deploy and destroy from GitHub.

## Cost

No NAT and no customer KMS key. The serverless part is on demand. The container part (ALB, interface endpoints, 2 Fargate tasks) is billed continuously, about $0.12/h, so the stack is destroyed when not in use. Only the state bucket remains.

## Roadmap

M0 to M9 done (foundation, ingestion, processing, events, observability and security, CI/CD, front end + Cognito, VPC without NAT, ECS Fargate containers behind an ALB, resilience: PITR, AWS Backup, S3 replication). Next: Bedrock (weekly coach summary), RAG and an agent.
