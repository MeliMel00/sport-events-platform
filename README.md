# training-events

Pipeline événementiel AWS serverless sur mes activités sportives, en Terraform et TypeScript (Node.js 24) (`eu-west-3`).

```
POST /activities ─▶ API Gateway ─┐
                                 ├─▶ SQS (+ DLQ) ─▶ Lambda ─▶ DynamoDB ─▶ EventBridge …
CSV sur S3 ─▶ Lambda import_csv ─┘
```

## Arborescence

| Dossier | Contenu |
| --- | --- |
| `infra/main.tf` | Branche les étapes entre elles. C'est ici qu'on lance `terraform` |
| `infra/modules/ingestion/` | Étape 1 : file SQS + DLQ, API `POST /activities`, import CSV depuis S3 |
| `infra/modules/processing/` | Étape 2 : table DynamoDB, Lambda déclenchée par la file |
| `infra/modules/lambda_function/` | Brique commune à chaque Lambda : rôle, logs (7 j), droits, code |
| `src/<fonction>/handler.ts` | Code TypeScript de chaque Lambda (SDK v3 fourni par le runtime, non embarqué) |
| `dist/` | Code compilé par `npm run build` (esbuild), c'est lui que Terraform zippe. Non versionné |
| `tests/` | Tests locaux sans AWS : `npm test` (Node exécute le `.ts` directement) |
| `samples/` | Données de test (CSV, JSON) |
| `docs/` | Carnet de formation, servi avec `bash docs/serve.sh` (http://localhost:8042) |

## Commandes

```bash
aws sso login --use-device-code
npm ci && npm run check   # types, tests, puis build dans dist/
cd infra && terraform init && terraform apply
terraform destroy   # en fin de séance : le polling SQS de Lambda tourne en continu
```
