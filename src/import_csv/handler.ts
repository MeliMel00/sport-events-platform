import { S3Client, GetObjectCommand } from "@aws-sdk/client-s3";
import { SQSClient, SendMessageCommand } from "@aws-sdk/client-sqs";
import type { S3Event } from "aws-lambda";
import { parseCsv } from "./csv.ts";
import { toIsoDate } from "./date.ts";

const s3 = new S3Client({});
const sqs = new SQSClient({});
const QUEUE_URL = process.env.QUEUE_URL;

export const handler = async (event: S3Event): Promise<void> => {
  for (const record of event.Records) {
    const bucket = record.s3.bucket.name;
    // Dans l'événement S3, les espaces sont encodés en "+" et le reste en %XX
    const key = decodeURIComponent(record.s3.object.key.replace(/\+/g, " "));

    const obj = await s3.send(new GetObjectCommand({ Bucket: bucket, Key: key }));
    if (!obj.Body) throw new Error(`objet vide : ${key}`);
    const content = (await obj.Body.transformToString("utf-8")).replace(/^﻿/, ""); // retire le BOM

    let sent = 0;
    for (const row of parseCsv(content)) {
      const rawDate = row["Activity Date"]
      if (rawDate === undefined)
        throw new Error("No date")
      const message = {
        id: row["Activity ID"],
        date: toIsoDate(rawDate),
        sport: row["Activity Type"],
      };
      await sqs.send(new SendMessageCommand({ QueueUrl: QUEUE_URL, MessageBody: JSON.stringify(message) }));
      sent += 1;
    }

    console.log(JSON.stringify({ file: key, sent }));
  }
};
