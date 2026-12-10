"""Demo de Kafka: un mismo codigo, dos roles (producer y consumer) segun ROLE.

Expone metricas Prometheus en :8000/metrics y un /healthz en el mismo puerto.
"""
import json
import logging
import os
import signal
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from kafka import KafkaConsumer, KafkaProducer, TopicPartition
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Gauge, generate_latest

ROLE = os.getenv("ROLE", "producer")
BOOTSTRAP = os.getenv("KAFKA_BOOTSTRAP", "lab-kafka-bootstrap.kafka.svc:9092")
TOPIC = os.getenv("KAFKA_TOPIC", "demo-events")
GROUP = os.getenv("KAFKA_GROUP", "kafka-demo-consumer")
INTERVAL = float(os.getenv("PRODUCE_INTERVAL_SECONDS", "1"))
PORT = int(os.getenv("METRICS_PORT", "8000"))

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger(ROLE)

PRODUCED = Counter("kafka_demo_messages_produced_total", "Mensajes enviados a Kafka")
PRODUCE_ERRORS = Counter("kafka_demo_produce_errors_total", "Errores al producir")
CONSUMED = Counter("kafka_demo_messages_consumed_total", "Mensajes leidos de Kafka")
LAG = Gauge("kafka_demo_consumer_lag", "Mensajes pendientes (end offset - posicion)")
CONNECTED = Gauge("kafka_demo_connected", "1 si el cliente esta conectado a Kafka")

stop = threading.Event()
ready = threading.Event()


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/metrics":
            body = generate_latest()
            self.send_response(200)
            self.send_header("Content-Type", CONTENT_TYPE_LATEST)
        elif self.path == "/healthz":
            body, code = b"ok", 200
            self.send_response(code)
        elif self.path == "/readyz":
            body = b"ready" if ready.is_set() else b"not ready"
            self.send_response(200 if ready.is_set() else 503)
        else:
            body = b"not found"
            self.send_response(404)
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):  # silenciar access log
        pass


def run_producer():
    producer = None
    while not stop.is_set() and producer is None:
        try:
            producer = KafkaProducer(
                bootstrap_servers=BOOTSTRAP,
                value_serializer=lambda v: json.dumps(v).encode(),
                acks="all",
                retries=5,
            )
        except Exception as exc:  # broker todavia no esta
            log.warning("kafka no disponible (%s), reintento en 5s", exc)
            time.sleep(5)
    CONNECTED.set(1)
    ready.set()
    n = 0
    while not stop.is_set():
        n += 1
        try:
            producer.send(TOPIC, {"seq": n, "ts": time.time()}).get(timeout=10)
            PRODUCED.inc()
            log.info("produced seq=%d", n)
        except Exception as exc:
            PRODUCE_ERRORS.inc()
            log.error("error al producir: %s", exc)
        time.sleep(INTERVAL)
    producer.close()


def run_consumer():
    consumer = None
    while not stop.is_set() and consumer is None:
        try:
            consumer = KafkaConsumer(
                TOPIC,
                bootstrap_servers=BOOTSTRAP,
                group_id=GROUP,
                auto_offset_reset="earliest",
                enable_auto_commit=True,
                value_deserializer=lambda b: json.loads(b.decode()),
                consumer_timeout_ms=2000,
            )
        except Exception as exc:
            log.warning("kafka no disponible (%s), reintento en 5s", exc)
            time.sleep(5)
    CONNECTED.set(1)
    ready.set()
    while not stop.is_set():
        for msg in consumer:  # termina tras consumer_timeout_ms sin mensajes
            CONSUMED.inc()
            log.info("consumed seq=%s partition=%d offset=%d", msg.value.get("seq"), msg.partition, msg.offset)
            if stop.is_set():
                break
        try:
            lag = 0
            for tp in consumer.assignment():
                end = consumer.end_offsets([tp])[tp]
                lag += max(0, end - consumer.position(tp))
            LAG.set(lag)
        except Exception as exc:
            log.warning("no pude calcular el lag: %s", exc)
    consumer.close()


def main():
    server = ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: stop.set())
    log.info("arrancando role=%s bootstrap=%s topic=%s", ROLE, BOOTSTRAP, TOPIC)
    (run_producer if ROLE == "producer" else run_consumer)()
    server.shutdown()
    sys.exit(0)


if __name__ == "__main__":
    main()
