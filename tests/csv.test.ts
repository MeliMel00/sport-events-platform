import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { parseCsv } from "../src/import_csv/csv.ts";

test("guillemets, virgules et retours à la ligne dans un champ", () => {
  const rows = parseCsv('Activity ID,Activity Name\r\n1,"Sortie, ""longue""\nau parc"\r\n\r\n');
  assert.deepEqual(rows, [{ "Activity ID": "1", "Activity Name": 'Sortie, "longue"\nau parc' }]);
});

test("le CSV d'exemple donne 3 activités", () => {
  const rows = parseCsv(readFileSync(new URL("../samples/activities.csv", import.meta.url), "utf-8"));
  assert.equal(rows.length, 3);
  assert.ok(rows.every((r) => r["Activity ID"] && r["Activity Type"]));
});

test("un fichier vide ne donne rien", () => {
  assert.deepEqual(parseCsv(""), []);
});
