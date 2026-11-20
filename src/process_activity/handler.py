import json
import os
from decimal import Decimal

import boto3
from botocore.exceptions import ClientError

table = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])


def process(body):
    # Un corps qui n'est pas du JSON lève une exception : le message sera en échec
    # parse_float=Decimal : DynamoDB refuse les float Python (ex. une distance 10.5)
    activity = json.loads(body, parse_float=Decimal)

    if "id" not in activity or "sport" not in activity:
        raise ValueError("champ id ou sport manquant")
    activity["id"] = str(activity["id"])  # la clé est de type S, même si on reçoit 2001

    try:
        table.put_item(
            Item=activity,
            ConditionExpression="attribute_not_exists(id)",
        )
        print(json.dumps({"saved": activity["id"]}))
    except ClientError as e:
        if e.response["Error"]["Code"] != "ConditionalCheckFailedException":
            raise
        print(json.dumps({"duplicate": activity["id"]}))  # doublon : pas une erreur


def lambda_handler(event, context):
    failures = []
    for record in event["Records"]:
        try:
            process(record["body"])
        except Exception as e:
            print(json.dumps({"error": str(e), "messageId": record["messageId"]}))
            failures.append({"itemIdentifier": record["messageId"]})
    return {"batchItemFailures": failures}
