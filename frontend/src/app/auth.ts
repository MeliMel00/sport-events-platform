import { Injectable, inject, signal } from '@angular/core';
import { User, UserManager, WebStorageStateStore } from 'oidc-client-ts';
import { APP_CONFIG } from './tokens';

// Connexion via la page hébergée par Cognito, flux "code" + PKCE :
// 1. login() envoie l'utilisateur sur la page Cognito
// 2. Cognito le renvoie sur le site avec ?code=...
// 3. handleCallback() échange ce code contre les jetons (id, access, refresh)
@Injectable({ providedIn: 'root' })
export class Auth {
  private readonly config = inject(APP_CONFIG);
  private readonly origin = window.location.origin + '/';

  private readonly manager = new UserManager({
    authority: this.config.authority,
    client_id: this.config.clientId,
    redirect_uri: this.origin,
    response_type: 'code',
    scope: 'openid email',
    // sessionStorage : les jetons disparaissent à la fermeture de l'onglet
    userStore: new WebStorageStateStore({ store: window.sessionStorage }),
  });

  readonly user = signal<User | null>(null);

  async init(): Promise<void> {
    const params = new URLSearchParams(window.location.search);
    if (params.has('code') && params.has('state')) {
      await this.manager.signinRedirectCallback();
      window.history.replaceState({}, '', '/'); // enlève ?code=... de l'URL
    }
    const user = await this.manager.getUser();
    this.user.set(user && !user.expired ? user : null);
  }

  login(): Promise<void> {
    return this.manager.signinRedirect();
  }

  // Cognito n'annonce pas de "end_session_endpoint" standard : on appelle sa page /logout
  async logout(): Promise<void> {
    await this.manager.removeUser();
    const url = new URL('/logout', this.config.loginDomain);
    url.searchParams.set('client_id', this.config.clientId);
    url.searchParams.set('logout_uri', this.origin);
    window.location.assign(url.toString());
  }

  accessToken(): string | undefined {
    return this.user()?.access_token;
  }
}
