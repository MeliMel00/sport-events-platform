import { test } from "node:test";
import assert from "node:assert/strict";
import { toIsoDate } from "../src/import_csv/date.ts";

test("une date Strava devient ISO 8601 en UTC", () => {
  assert.equal(toIsoDate("Nov 1, 2026, 8:00:00 AM"), "2026-11-01T08:00:00.000Z");   // quel résultat attends-tu ?
});

test("une date illisible lève une erreur", () => {
  assert.throws(() => toIsoDate("pas une date"));                        // un texte qui n'est pas une date
});