# training-events

Pipeline événementiel AWS serverless sur mes activités sportives, en Terraform et Python (`eu-west-3`).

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
| `src/<fonction>/handler.py` | Code Python de chaque Lambda |
| `samples/` | Données de test (CSV, JSON) |
| `docs/` | Carnet de formation, servi avec `bash docs/serve.sh` (http://localhost:8042) |

## Commandes

```bash
aws sso login --use-device-code
cd infra && terraform init && terraform apply
terraform destroy   # en fin de séance : le polling SQS de Lambda tourne en continu
```
