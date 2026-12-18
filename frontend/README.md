# Front

Application Angular : connexion par Cognito (flux code + PKCE) et envoi d'une activité à l'API.

```bash
npm ci
npm start       # http://localhost:4200
npm run build
```

La configuration est lue au démarrage dans `/config.json`, généré par `deploy.yml` à partir des sorties Terraform.
