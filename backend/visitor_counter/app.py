"""Visitor counter Lambda function.

API Gateway calls this function for two routes:

    GET  /count  -> return the current count without changing it
    POST /count  -> add 1 to the count and return the new total

The count is one item in a DynamoDB table:

    { "id": "visitors", "count": 42 }

The website POSTs once per browser session and GETs afterwards, so
refreshing the page doesn't inflate the number.
"""

import json
import os

import boto3

COUNTER_ID = "visitors"

# Created once per Lambda container and reused across requests (faster).
_table = None


def _get_table():
    global _table
    if _table is None:
        _table = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])
    return _table


def lambda_handler(event, context):
    """Entry point that AWS Lambda calls."""
    return handle(event, _get_table())


def handle(event, table):
    """The real logic. Takes the table as an argument so tests can pass a fake one."""
    method = event.get("requestContext", {}).get("http", {}).get("method", "GET")

    if method == "POST":
        count = increment(table)
    elif method == "GET":
        count = read(table)
    else:
        return _response(405, {"error": "Method not allowed"})

    return _response(200, {"count": count})


def increment(table):
    # ADD is atomic: two visitors at the same instant both get counted.
    # If the item doesn't exist yet, DynamoDB creates it starting from 0.
    result = table.update_item(
        Key={"id": COUNTER_ID},
        UpdateExpression="ADD #c :one",
        ExpressionAttributeNames={"#c": "count"},
        ExpressionAttributeValues={":one": 1},
        ReturnValues="UPDATED_NEW",
    )
    return int(result["Attributes"]["count"])


def read(table):
    item = table.get_item(Key={"id": COUNTER_ID}).get("Item")
    return int(item["count"]) if item else 0


def _response(status, body):
    # CORS headers are added by API Gateway (see terraform/api.tf).
    return {
        "statusCode": status,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(body),
    }
