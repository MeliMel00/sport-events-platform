import csv
import io
import json
import os
import urllib.parse

import boto3

s3 = boto3.client("s3")
sqs = boto3.client("sqs")
QUEUE_URL = os.environ["QUEUE_URL"]


def lambda_handler(event, context):
    for record in event["Records"]:
        bucket = record["s3"]["bucket"]["name"]
        key = urllib.parse.unquote_plus(record["s3"]["object"]["key"])

        obj = s3.get_object(Bucket=bucket, Key=key)
        content = obj["Body"].read().decode("utf-8-sig")

        sent = 0
        for row in csv.DictReader(io.StringIO(content)):
            message = {
                "id": row["Activity ID"],
                "date": row["Activity Date"],
                "sport": row["Activity Type"],
            }
            sqs.send_message(QueueUrl=QUEUE_URL, MessageBody=json.dumps(message))
            sent += 1

        print(json.dumps({"file": key, "sent": sent}))
