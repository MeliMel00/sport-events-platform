# training-events

Pipeline **serverless et événementiel** sur AWS, avec un front **Angular**, qui ingère mes activités sportives (API ou export Strava en CSV), les enregistre sans doublon, publie un événement par nouvelle activité, envoie un email lisible et tient des statistiques hebdomadaires par sport.

Infrastructure en **Terraform** (modules par étape), code en **TypeScript sur Node.js 24**, déploiement par **GitHub Actions avec OIDC** (aucune clé AWS stockée). Région `eu-west-3`, coût visé : ~0 $.

## Architecture

```
Angular (S3 privé + CloudFront, OAC)
   │ connexion Cognito (code + PKCE)
   ▼          (jeton JWT)
POST /activities ──▶ API Gateway HTTP ──┐
                                        ├──▶ SQS activities ──▶ Lambda process_activity ──▶ DynamoDB
CSV Strava ──▶ S3 ──▶ Lambda import_csv ┘        │ (DLQ)         (validation, écriture        │
                         │ (asynchrone)          ▼                idempotente)                │ Stream
                         ▼                 DLQ activities                                     ▼
                 SQS import-failures                                   EventBridge Pipe (INSERT, filtre)
                                                                                              │
                                                                                              ▼
                                                                          Bus EventBridge training-events
                                                                                 │                 │
                                                                    input transformer          Step Functions
                                                                                 ▼              (JSONata, sans Lambda)
                                                                     SNS ──▶ email « 🏃 Run… »     │
                                                                                                    ▼
                                                                                 DynamoDB : compteur par semaine ISO
                                                                                 et par sport (idempotent)

Toutes les DLQ, erreurs Lambda, échecs du Pipe et de la Step Function ──▶ alarmes CloudWatch ──▶ SNS alertes ──▶ email
```

| Étape (module) | Services | Rôle |
| --- | --- | --- |
| `frontend` | S3, CloudFront | Servir le site Angular (bucket privé, OAC, HTTPS, en-têtes de sécurité) |
| `auth` | Cognito | Comptes, page de connexion hébergée, jetons JWT |
| `ingestion` | API Gateway HTTP, SQS, S3, Lambda | Recevoir une activité (API protégée par JWT) ou un CSV, tout mettre dans une file |
| `processing` | Lambda, DynamoDB | Valider et enregistrer chaque activité une seule fois |
| `events` | DynamoDB Streams, EventBridge Pipes, EventBridge, SNS, Step Functions | Publier « nouvelle activité », notifier, calculer les stats |
| `monitoring` | CloudWatch, SNS | Alarmes et topic d'alertes |
| `lambda_function` | IAM, Lambda, CloudWatch Logs | Brique commune : rôle minimal, logs 7 jours, X-Ray, code |

## Choix techniques

| Sujet | Choix | Pourquoi |
| --- | --- | --- |
| Découplage | API et import écrivent dans **SQS**, pas directement en base | Absorber les pics, rejouer, isoler les erreurs |
| Doublons | `PutItem` avec `attribute_not_exists(id)` | Une activité reçue deux fois n'est enregistrée qu'une fois |
| Échecs partiels | `ReportBatchItemFailures` | Un message invalide ne fait pas rejouer tout le lot |
| Publication | **Stream + Pipe** plutôt qu'un `PutEvents` dans la Lambda | Pas de double écriture : l'événement existe si et seulement si la ligne existe |
| Boucle récursive | Filtre du Pipe : INSERT d'activités seulement, pas les lignes `stats#` | La Step Function écrit dans la table qu'écoute le Pipe |
| Stats | Step Functions Standard en **JSONata**, appel direct à DynamoDB | Aucune Lambda à maintenir ; compteur idempotent (ensemble d'IDs) |
| Validation | À la frontière, date ISO 8601 stricte | Une donnée invalide part en DLQ au lieu de casser plus loin |
| Authentification | **Cognito** + authorizer **JWT** sur l'API ; flux `code` + PKCE, app client sans secret | Le front ne voit jamais le mot de passe ; API Gateway vérifie le jeton sans Lambda |
| Front | Angular sur **S3 privé + CloudFront (OAC)**, config lue dans `config.json` au démarrage | Aucun bucket public, rien de codé en dur, cache mondial et HTTPS gratuits |
| Chiffrement | Clés gérées par AWS / SQS, pas de clé KMS client | 1 $/mois par clé évité ; SNS non chiffré car une clé gérée par AWS empêcherait EventBridge et CloudWatch de publier |

## Fiabilité : rien ne se perd en silence

| Où ça peut échouer | Ce qui se passe | Qui prévient |
| --- | --- | --- |
| `process_activity` (lu depuis SQS) | 3 réceptions puis **DLQ de la file** | Alarme « DLQ non vide » |
| `import_csv` (invoqué en asynchrone par S3) | 2 nouveaux essais puis **destination en cas d'échec** (événement + erreur) | Alarme « échecs d'import » |
| Pipe stream → bus | 3 essais puis DLQ | Alarme `ExecutionFailed` + DLQ |
| Cibles EventBridge (SNS, Step Functions) | Retry 1 h puis DLQ | Alarme « DLQ events » |
| Step Function | `Retry` sur les erreurs passagères de DynamoDB, logs des échecs | Alarme `ExecutionsFailed` |

## Sécurité

- Rôle IAM **par fonction**, limité à ses ressources ; conditions `aws:SourceArn` / `aws:SourceAccount` contre le *confused deputy*
- Site servi par CloudFront seulement (OAC + `AWS:SourceArn`), HTTPS forcé, HSTS et `X-Frame-Options`
- API : jeton Cognito vérifié (émetteur, audience, signature, expiration), CORS limité au site, comptes créés par l'admin uniquement
- Bucket d'import privé, **HTTPS obligatoire** (`aws:SecureTransport`), CSV supprimés après 30 jours
- GitHub → AWS par **OIDC** : jeton court, rôle limité à ce dépôt et à l'environnement `dev` (`sub` au format immuable contre le *repojacking*)
- Email et identifiants hors du dépôt (`terraform.tfvars` ignoré, secrets GitHub)
- checkov sur chaque PR ; les règles ignorées sont justifiées une par une dans [`.checkov.yaml`](.checkov.yaml)

## Observabilité

- Logs JSON structurés dans les Lambdas, journal d'accès de l'API (une ligne JSON par requête)
- Traces X-Ray des Lambdas et de la Step Function
- 6 alarmes CloudWatch vers un topic d'alertes séparé du topic des activités

## CI/CD

| Workflow | Quand | Ce qu'il fait |
| --- | --- | --- |
| [`ci.yml`](.github/workflows/ci.yml) | Chaque pull request | Types, tests, build, build Angular ; `terraform fmt -check`, `validate`, tflint, checkov. Sans accès AWS |
| [`deploy.yml`](.github/workflows/deploy.yml) | À la main (`workflow_dispatch`) | `plan`, `apply` ou `destroy` ; rôle endossé par OIDC ; après l'apply, publication du front (`s3 sync`, invalidation) ; confirmation tapée pour `apply` / `destroy` |

L'état Terraform est dans un bucket S3 (versionné, chiffré, verrou natif `use_lockfile`), partagé entre le poste et GitHub Actions. Le bucket d'état et le rôle OIDC sont créés **hors** du projet : un `destroy` ne doit jamais les emporter.

## Lancer le projet

Prérequis : Node.js 24, Terraform ≥ 1.10, AWS CLI v2, un compte AWS de test.

```bash
npm ci && npm run check                       # types, tests, build dans dist/

# Depuis GitHub (recommandé)
gh workflow run deploy.yml -f action=plan
gh workflow run deploy.yml -f action=apply -f confirm=apply
gh workflow run deploy.yml -f action=destroy -f confirm=destroy

# Ou depuis le poste
aws sso login --use-device-code
cd infra
terraform init -backend-config="bucket=<bucket d'état>"
terraform apply                               # demande notification_email
terraform destroy                             # en fin de séance
```

Après chaque `apply`, confirmer l'abonnement SNS reçu par email.

## Tester

```bash
npm test                                                     # tests locaux, sans AWS
API=$(terraform -chdir=infra output -raw api_url)
curl -i -X POST "${API}activities" -d @samples/activity.json # 401 : pas de jeton
terraform -chdir=infra output -raw front_url                 # se connecter, envoyer une activité
aws s3 cp samples/activities.csv "s3://$(terraform -chdir=infra output -raw imports_bucket)/"
```

Scénarios vérifiés sur AWS : connexion Cognito puis activité enregistrée depuis le site, 401 sans jeton, bucket du site en direct 403, CORS refusé aux autres origines, doublon ignoré, message invalide → DLQ → alarme, CSV invalide → file d'échecs → alarme, Step Function cassée → alarme, HTTP refusé sur le bucket, déploiement et destruction complets depuis GitHub.

## Coûts

Tout est à la demande, sans NAT, sans clé KMS client, sans IP publique : quelques centimes par mois au plus. Le projet est détruit après chaque séance, car le polling SQS de Lambda consomme des requêtes en continu. Seul le bucket d'état reste.

## Arborescence

| Chemin | Contenu |
| --- | --- |
| `infra/main.tf` | Branche les étapes entre elles |
| `infra/modules/<étape>/` | Une étape du pipeline par module |
| `frontend/` | Application Angular |
| `src/<fonction>/handler.ts` | Code de chaque Lambda (SDK v3 fourni par le runtime) |
| `dist/` | Build esbuild zippé par Terraform (non versionné) |
| `tests/` | Tests `node --test`, sans AWS |
| `samples/` | Données de test |
| `docs/` | Carnet de formation et fiches de révision (`bash docs/serve.sh` → http://localhost:8042) |

## Feuille de route

M0 à M6 faits (socle, ingestion, traitement, événements, observabilité et sécurité, CI/CD, front + Cognito). Ensuite : réseau VPC, résilience (PITR, sauvegardes, réplication), puis Bedrock (résumé coach de la semaine), RAG et agent.
