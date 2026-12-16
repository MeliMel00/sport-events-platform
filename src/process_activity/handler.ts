import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, PutCommand } from "@aws-sdk/lib-dynamodb";
import type { SQSBatchItemFailure, SQSBatchResponse, SQSEvent } from "aws-lambda";

// Le "Document client" convertit les objets JS en format DynamoDB (et inversement)
const db = DynamoDBDocumentClient.from(new DynamoDBClient({}));
const TABLE_NAME = process.env.TABLE_NAME;

// Ce qu'on exige d'une activité. Le reste des champs est gardé tel quel.
type Activity = { id: string; sport: string; [field: string]: unknown };

// La forme exacte produite par toISOString() : 2026-11-01T08:00:00.000Z
const ISO_DATE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/;

// Une ligne de log = toujours les mêmes champs, pour pouvoir filtrer dessus
function log(level: "INFO" | "ERROR", msg: string, fields: Record<string, unknown>): void {
  console.log(JSON.stringify({ level, msg, ...fields }));
}

// Retrouver l'id même dans un message invalide (sinon undefined)
function idOf(body: string): string | undefined {
  try {
    const data = JSON.parse(body);
    return data?.id === undefined ? undefined : String(data.id);
  } catch {
    return undefined; // pas du JSON : pas d'id
  }
}

function parseActivity(body: string): Activity {
  // Un corps qui n'est pas du JSON lève une exception : le message sera en échec
  const data: unknown = JSON.parse(body);
  if (typeof data !== "object" || data === null || !("id" in data) || !("sport" in data)) {
    throw new Error("champ id ou sport manquant");
  }
  if (!("date" in data) || typeof data.date !== "string" || !ISO_DATE.test(data.date)) {
    throw new Error("Not a real date");
  }
  // la clé est de type S, même si on reçoit 2001
  return { ...data, id: String(data.id), sport: String(data.sport), date: data.date };
}

async function processBody(body: string, messageId: string): Promise<void> {
  const activity = parseActivity(body);
  try {
    await db.send(
      new PutCommand({
        TableName: TABLE_NAME,
        Item: activity,
        ConditionExpression: "attribute_not_exists(id)",
      }),
    );
    log("INFO", "saved", { activityId: activity.id, messageId });
  } catch (e) {
    if (!(e instanceof Error) || e.name !== "ConditionalCheckFailedException") throw e;
    log("INFO", "duplicate", { activityId: activity.id, messageId }); // doublon : pas une erreur
  }
}

export const handler = async (event: SQSEvent): Promise<SQSBatchResponse> => {
  const failures: SQSBatchItemFailure[] = [];
  for (const record of event.Records) {
    try {
      await processBody(record.body, record.messageId);
    } catch (e) {
      const error = e instanceof Error ? e.message : String(e);
      log("ERROR", error, { activityId: idOf(record.body), messageId: record.messageId });
      failures.push({ itemIdentifier: record.messageId });
    }
  }
  return { batchItemFailures: failures };
};
