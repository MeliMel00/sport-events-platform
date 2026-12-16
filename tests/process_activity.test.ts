// Teste le handler en local, avec une table simulée en mémoire (aucun appel AWS)
import { test, mock } from "node:test";
import assert from "node:assert/strict";
import { DynamoDBDocumentClient, type PutCommand } from "@aws-sdk/lib-dynamodb";
import type { SQSEvent } from "aws-lambda";

process.env.TABLE_NAME = "fake-table";
const table = new Map<string, Record<string, unknown>>();

// Remplace l'envoi vers DynamoDB : reproduit attribute_not_exists(id)
mock.method(DynamoDBDocumentClient.prototype, "send", async (command: PutCommand) => {
  const item = command.input.Item as Record<string, unknown> & { id: string };
  if (table.has(item.id)) {
    const err = new Error("The conditional request failed");
    err.name = "ConditionalCheckFailedException";
    throw err;
  }
  table.set(item.id, item);
});

// Import après le mock, car le module crée son client au chargement
const { handler } = await import("../src/process_activity/handler.ts");
const sqsEvent = (...bodies: string[]) =>
  ({ Records: bodies.map((body, i) => ({ messageId: `m${i}`, body })) }) as SQSEvent;

test("une activité valide est enregistrée, id converti en chaîne", async () => {
  const res = await handler(sqsEvent('{"id": 2001, "sport": "Run", "distance": 10.5, "date":"2026-11-01T08:00:00.000Z"}'));
  assert.deepEqual(res, { batchItemFailures: [] });
  assert.equal(table.get("2001")?.distance, 10.5);
});

test("un doublon n'est pas un échec", async () => {
  const res = await handler(sqsEvent('{"id": "2001", "sport": "Run", "date":"2026-11-01T08:00:00.000Z"}'));
  assert.deepEqual(res, { batchItemFailures: [] });
  assert.equal(table.size, 1);
});

test("seuls les messages invalides sont en échec dans le lot", async () => {
  const res = await handler(sqsEvent("pas du json", '{"id": "3"}', '{"id": "4", "sport": "Ride", "date":"2026-11-01T08:00:00.000Z"}'));
  assert.deepEqual(res, { batchItemFailures: [{ itemIdentifier: "m0" }, { itemIdentifier: "m1" }] });
  assert.ok(table.has("4"));
});

test("une activité sans date est en échec", async () => {
  const res = await handler(sqsEvent('{"id": "5", "sport": "Run"}'));
  assert.deepEqual(res, { batchItemFailures: [{ itemIdentifier: "m0" }] });
  assert.equal(table.has("5"), false);
});

test("une date qui n'est pas en ISO 8601 est en échec", async () => {
  const res = await handler(sqsEvent(
    '{"id": "6", "sport": "Run", "date": null}',  // une date piège
    '{"id": "7", "sport": "Run", "date": "1246"}',  // une 2e : null ? un nombre ?
  ));
  assert.deepEqual(res, { batchItemFailures: [{ itemIdentifier: "m0" } , {itemIdentifier: "m1"}] });
  assert.equal(table.has("6") || table.has("7"), false);
});
