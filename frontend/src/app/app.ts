import { Component, OnInit, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { Auth } from './auth';
import { APP_CONFIG } from './tokens';

@Component({
  imports: [FormsModule],
  selector: 'app-root',
  styleUrl: './app.css',
  templateUrl: './app.html',
})
export class App implements OnInit {
  protected readonly auth = inject(Auth);
  private readonly config = inject(APP_CONFIG);

  protected readonly sports = ['Run', 'Ride', 'Swim', 'Walk'];
  protected sport = 'Run';
  protected date = new Date().toISOString().slice(0, 16); // format attendu par <input type="datetime-local">
  protected readonly status = signal('');
  protected readonly sending = signal(false);

  async ngOnInit(): Promise<void> {
    try {
      await this.auth.init();
    } catch (err) {
      console.error(err);
      this.status.set('La connexion a échoué, réessaie.');
    }
  }

  async send(): Promise<void> {
    const token = this.auth.accessToken();
    if (!token) return;

    const activity = {
      id: crypto.randomUUID(),
      sport: this.sport,
      date: new Date(this.date).toISOString(),
    };

    this.sending.set(true);
    this.status.set('');
    try {
      const res = await fetch(new URL('activities', this.config.apiUrl), {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify(activity),
      });
      this.status.set(
        res.ok
          ? `Activité envoyée (${activity.sport}, id ${activity.id.slice(0, 8)}…)`
          : res.status === 401
            ? 'Session expirée : reconnecte-toi.'
            : `Refusé par l'API (${res.status})`,
      );
    } catch {
      this.status.set("Impossible de joindre l'API.");
    } finally {
      this.sending.set(false);
    }
  }
}
