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
| `infra/` | Terraform : un fichier par étape du pipeline (`ingestion_*`, `processing_*`…) |
| `infra/modules/lambda_function/` | Module réutilisé par chaque Lambda : rôle, logs (7 j), droits, code |
| `src/<fonction>/handler.py` | Code Python de chaque Lambda |
| `samples/` | Données de test (CSV, JSON) |
| `docs/` | Carnet de formation, servi avec `bash docs/serve.sh` (http://localhost:8042) |

## Commandes

```bash
aws sso login --use-device-code
cd infra && terraform init && terraform apply
terraform destroy   # en fin de séance : le polling SQS de Lambda tourne en continu
```
