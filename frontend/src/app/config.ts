// Configuration lue au démarrage dans /config.json.
// Ce fichier est écrit par le déploiement (terraform output front_config) : rien n'est codé en dur ici.
export interface AppConfig {
  apiUrl: string;
  authority: string; // émetteur des jetons (user pool Cognito)
  clientId: string; // app client Cognito
  loginDomain: string; // page de connexion hébergée par Cognito
}

export async function loadConfig(): Promise<AppConfig> {
  const res = await fetch('/config.json', { cache: 'no-store' });
  if (!res.ok) throw new Error(`config.json introuvable (${res.status})`);
  return res.json();
}
