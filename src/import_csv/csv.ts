export type CsvRow = Record<string, string>;

// Petit lecteur CSV (RFC 4180) : gère les champs entre guillemets, les virgules
// et retours à la ligne dans ces champs, et "" pour un guillemet.
// Node n'a pas d'équivalent de csv.DictReader : on évite ainsi une dépendance.
export function parseCsv(text: string): CsvRow[] {
  const rows: string[][] = [];
  let row: string[] = [];
  let field = "";
  let inQuotes = false;

  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (inQuotes) {
      if (c === '"' && text[i + 1] === '"') { field += '"'; i++; }
      else if (c === '"') inQuotes = false;
      else field += c;
    } else if (c === '"') inQuotes = true;
    else if (c === ",") { row.push(field); field = ""; }
    else if (c === "\n" || c === "\r") {
      if (c === "\r" && text[i + 1] === "\n") i++;
      row.push(field); rows.push(row); row = []; field = "";
    } else field += c;
  }
  if (field !== "" || row.length > 0) { row.push(field); rows.push(row); }

  // Comme DictReader : la 1re ligne donne les noms de colonnes, les lignes vides sont ignorées
  const [header, ...data] = rows.filter((r) => r.some((v) => v !== ""));
  if (!header) return [];
  return data.map((r) => Object.fromEntries(header.map((h, j) => [h, r[j] ?? ""])));
}
