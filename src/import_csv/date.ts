// Convertit une date de l'export Strava ("Nov 1, 2026, 8:00:00 AM", en UTC) en ISO 8601
export function toIsoDate(raw: string): string {
  const date = new Date(raw + " UTC");          // précise le fuseau

  if (Number.isNaN(date.getTime())) {          // une date illisible donne NaN
    throw new Error(`date illisible : ${raw}`);
  }
  return date.toISOString();                         // quelle méthode donne le format ISO ?
}