"""SQS -> DynamoDB processor.

Cada mensaje SQS trae un JSON con al menos `id`. El handler lo guarda en DynamoDB
y devuelve los mensajes que fallaron con el formato de "partial batch response",
para que SQS reintente solo esos y los mande a la DLQ cuando se agotan los reintentos.
"""
import json
import logging
import os
import time

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

_table = None


def _get_table():
    """Cliente perezoso: permite importar el modulo en los tests sin credenciales."""
    global _table
    if _table is None:
        kwargs = {}
        endpoint = os.environ.get("AWS_ENDPOINT_URL")
        if endpoint:
            kwargs["endpoint_url"] = endpoint
        _table = boto3.resource("dynamodb", **kwargs).Table(os.environ["TABLE_NAME"])
    return _table


def parse_record(record):
    """Convierte un record SQS en el item a guardar. Lanza ValueError si es invalido."""
    try:
        body = json.loads(record["body"])
    except (json.JSONDecodeError, TypeError) as exc:
        raise ValueError(f"body no es JSON: {exc}") from exc
    if not isinstance(body, dict) or not body.get("id"):
        raise ValueError("el mensaje necesita un campo 'id'")
    return {
        "id": str(body["id"]),
        "status": str(body.get("status", "received")),
        "payload": json.dumps(body, sort_keys=True),
        "message_id": record.get("messageId", ""),
        "created_at": int(time.time()),
    }


def lambda_handler(event, context=None):
    table = _get_table()
    failures = []
    for record in event.get("Records", []):
        try:
            table.put_item(Item=parse_record(record))
        except Exception:  # noqa: BLE001 - cualquier error manda el mensaje a reintento
            logger.exception("fallo el mensaje %s", record.get("messageId"))
            failures.append({"itemIdentifier": record.get("messageId")})
    logger.info("procesados=%d fallidos=%d", len(event.get("Records", [])) - len(failures), len(failures))
    return {"batchItemFailures": failures}
