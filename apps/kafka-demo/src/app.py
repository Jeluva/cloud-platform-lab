"""Demo de Kafka: un mismo codigo, dos roles (producer y consumer) segun ROLE.

Cliente: confluent-kafka (librdkafka), con acks=all, idempotencia y commit manual despues de procesar.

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

from confluent_kafka import Consumer, KafkaError, KafkaException, Producer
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
    producer = Producer({
        "bootstrap.servers": BOOTSTRAP,
        "acks": "all",
        "enable.idempotence": True,  # sin duplicados aunque haya reintentos
        "linger.ms": 5,
        "client.id": "kafka-demo-producer",
    })
    while not stop.is_set():  # esperar al broker antes de marcar listo
        try:
            producer.list_topics(timeout=5)
            break
        except KafkaException as exc:
            log.warning("kafka no disponible (%s), reintento en 5s", exc)
            time.sleep(5)
    CONNECTED.set(1)
    ready.set()

    def delivered(err, msg):
        if err is not None:
            PRODUCE_ERRORS.inc()
            log.error("error al producir: %s", err)
        else:
            PRODUCED.inc()
            log.info("produced seq=%s partition=%d offset=%d", msg.key().decode(), msg.partition(), msg.offset())

    n = 0
    while not stop.is_set():
        n += 1
        try:
            producer.produce(TOPIC, key=str(n), value=json.dumps({"seq": n, "ts": time.time()}).encode(),
                             on_delivery=delivered)
        except BufferError:  # cola local llena: dejar que se vacie
            PRODUCE_ERRORS.inc()
            producer.poll(1)
        producer.poll(0)  # dispara los callbacks de entrega
        time.sleep(INTERVAL)
    producer.flush(10)


def run_consumer():
    consumer = Consumer({
        "bootstrap.servers": BOOTSTRAP,
        "group.id": GROUP,
        "auto.offset.reset": "earliest",
        "enable.auto.commit": False,  # commit despues de procesar: at-least-once
        "client.id": "kafka-demo-consumer",
    })
    consumer.subscribe([TOPIC])
    last_lag = 0.0
    while not stop.is_set():
        msg = consumer.poll(1.0)
        if msg is None:
            pass
        elif msg.error():
            if msg.error().code() != KafkaError._PARTITION_EOF:
                log.warning("error del consumer: %s", msg.error())
        else:
            if not ready.is_set():
                CONNECTED.set(1)
                ready.set()
            value = json.loads(msg.value().decode())
            CONSUMED.inc()
            log.info("consumed seq=%s partition=%d offset=%d", value.get("seq"), msg.partition(), msg.offset())
            consumer.commit(message=msg, asynchronous=True)
        if time.time() - last_lag > 5:
            last_lag = time.time()
            try:
                lag = 0
                for tp in consumer.position(consumer.assignment()):
                    _, high = consumer.get_watermark_offsets(tp, timeout=5)
                    if tp.offset >= 0:
                        lag += max(0, high - tp.offset)
                LAG.set(lag)
                if consumer.assignment() and not ready.is_set():
                    CONNECTED.set(1)
                    ready.set()
            except KafkaException as exc:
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
