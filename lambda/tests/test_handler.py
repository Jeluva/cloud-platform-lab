import json
import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

# Evita que boto3 se importe de verdad si no esta instalado.
sys.modules.setdefault("boto3", mock.MagicMock())

import handler  # noqa: E402


def record(body, message_id="m-1"):
    return {"messageId": message_id, "body": body if isinstance(body, str) else json.dumps(body)}


class ParseRecordTests(unittest.TestCase):
    def test_valid_message(self):
        item = handler.parse_record(record({"id": 42, "status": "new"}))
        self.assertEqual(item["id"], "42")
        self.assertEqual(item["status"], "new")
        self.assertEqual(item["message_id"], "m-1")

    def test_default_status(self):
        self.assertEqual(handler.parse_record(record({"id": "a"}))["status"], "received")

    def test_missing_id(self):
        with self.assertRaises(ValueError):
            handler.parse_record(record({"status": "x"}))

    def test_not_json(self):
        with self.assertRaises(ValueError):
            handler.parse_record(record("esto no es json"))


class HandlerTests(unittest.TestCase):
    def setUp(self):
        self.table = mock.MagicMock()
        patcher = mock.patch.object(handler, "_get_table", return_value=self.table)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_all_ok(self):
        event = {"Records": [record({"id": "1"}, "a"), record({"id": "2"}, "b")]}
        result = handler.lambda_handler(event)
        self.assertEqual(result, {"batchItemFailures": []})
        self.assertEqual(self.table.put_item.call_count, 2)

    def test_invalid_message_is_reported_as_failure(self):
        event = {"Records": [record({"id": "1"}, "ok"), record("basura", "bad")]}
        result = handler.lambda_handler(event)
        self.assertEqual(result, {"batchItemFailures": [{"itemIdentifier": "bad"}]})
        self.assertEqual(self.table.put_item.call_count, 1)

    def test_dynamodb_error_is_reported_as_failure(self):
        self.table.put_item.side_effect = RuntimeError("throttled")
        result = handler.lambda_handler({"Records": [record({"id": "1"}, "x")]})
        self.assertEqual(result, {"batchItemFailures": [{"itemIdentifier": "x"}]})

    def test_empty_event(self):
        self.assertEqual(handler.lambda_handler({}), {"batchItemFailures": []})


if __name__ == "__main__":
    unittest.main()
