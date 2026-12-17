import { bootstrapApplication } from '@angular/platform-browser';
import { appConfig } from './app/app.config';
import { App } from './app/app';
import { loadConfig } from './app/config';
import { APP_CONFIG } from './app/tokens';

// On lit config.json AVANT de démarrer Angular : l'app a besoin de l'URL de l'API et de Cognito.
loadConfig()
  .then((config) =>
    bootstrapApplication(App, {
      ...appConfig,
      providers: [...appConfig.providers, { provide: APP_CONFIG, useValue: config }],
    }),
  )
  .catch((err) => {
    console.error(err);
    document.body.textContent = 'Impossible de charger la configuration du site.';
  });
