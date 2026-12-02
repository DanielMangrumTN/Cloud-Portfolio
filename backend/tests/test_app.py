"""Tests for the visitor counter.

These run entirely on your computer: a small fake table stands in for
DynamoDB, so no AWS account or network is needed.

Run from the project folder:
    python -m pytest backend
"""

import json
import os
import sys
from decimal import Decimal

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "visitor_counter"))

import app  # noqa: E402


class FakeTable:
    """Behaves like the two DynamoDB table methods the function uses."""

    def __init__(self, start=None):
        self.items = {}
        if start is not None:
            self.items["visitors"] = {"id": "visitors", "count": Decimal(start)}

    def update_item(self, Key, UpdateExpression, ExpressionAttributeNames,
                    ExpressionAttributeValues, ReturnValues):
        assert UpdateExpression == "ADD #c :one"
        item = self.items.setdefault(Key["id"], {"id": Key["id"], "count": Decimal(0)})
        item["count"] += ExpressionAttributeValues[":one"]
        return {"Attributes": {"count": item["count"]}}  # DynamoDB returns Decimals

    def get_item(self, Key):
        item = self.items.get(Key["id"])
        return {"Item": item} if item else {}


def request(method):
    return {"requestContext": {"http": {"method": method}}}


def body_of(response):
    return json.loads(response["body"])


def test_first_visit_creates_counter_at_one():
    table = FakeTable()
    response = app.handle(request("POST"), table)
    assert response["statusCode"] == 200
    assert body_of(response) == {"count": 1}


def test_post_adds_one_each_time():
    table = FakeTable(start=41)
    assert body_of(app.handle(request("POST"), table))["count"] == 42
    assert body_of(app.handle(request("POST"), table))["count"] == 43


def test_get_reads_without_changing():
    table = FakeTable(start=7)
    assert body_of(app.handle(request("GET"), table))["count"] == 7
    assert body_of(app.handle(request("GET"), table))["count"] == 7


def test_get_before_any_visits_returns_zero():
    assert body_of(app.handle(request("GET"), FakeTable()))["count"] == 0


def test_count_is_a_plain_integer_in_json():
    # DynamoDB returns Decimal, which json.dumps can't handle; make sure we convert.
    response = app.handle(request("POST"), FakeTable(start=1))
    assert '"count": 2' in response["body"]


def test_other_methods_are_rejected():
    response = app.handle(request("DELETE"), FakeTable(start=5))
    assert response["statusCode"] == 405


def test_response_is_json():
    response = app.handle(request("GET"), FakeTable())
    assert response["headers"]["Content-Type"] == "application/json"
