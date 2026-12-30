"""Check collector requests against the OTLP Protobuf field numbers."""
import math
import os
import socket
import struct
import subprocess
import sys
import threading
from collections import defaultdict
from http.server import BaseHTTPRequestHandler, HTTPServer


def unpack_fields(data):
    cursor = iter(data)
    fields = defaultdict(list)

    def varint(first):
        value = 0
        for shift in range(0, 70, 7):
            value |= (first & 127) << shift
            if not first & 128:
                return value
            first = next(cursor)
        raise ValueError("Overlong Protobuf varint")

    for first in cursor:
        tag = varint(first)
        field, wire = divmod(tag, 8)
        if not field:
            raise ValueError("Invalid Protobuf field")
        if wire == 0:
            value = varint(next(cursor))
        else:
            width = {1: 8, 2: None, 5: 4}[wire]
            if width is None:
                width = varint(next(cursor))
            value = bytes([next(cursor) for _ in range(width)])
        fields[field].append(value)
    return fields


def one(fields, tag):
    value, = fields[tag]
    return value


def nested(fields, tag):
    return unpack_fields(one(fields, tag))


def attributes(fields, tag):
    entries = {}
    for value in fields[tag]:
        entry = unpack_fields(value)
        key = one(entry, 1)
        assert key not in entries
        entries[key] = nested(entry, 2)
    return entries


def check_payload(body):
    resource = nested(unpack_fields(body), 1)
    assert one(attributes(nested(resource, 1), 1)[b"service.name"], 1) == b"shop"
    scope = nested(resource, 2)
    assert one(nested(scope, 1), 1) == b"hemogram"
    return nested(scope, 2)


def uint(value):
    return int.from_bytes(value, "little")


class Collector(BaseHTTPRequestHandler):
    def log_message(self, _format, *_args):
        pass

    def do_POST(self):
        size = int(self.headers["Content-Length"])
        assert 0 < size < 4096
        payload = self.rfile.read(size)
        self.server.requests.append((self.path, dict(self.headers.items()), payload))
        self.send_response(200)
        self.send_header("Content-Type", "application/x-protobuf")
        self.send_header("Content-Length", "0")
        self.end_headers()


def run(binary, port, mode):
    env = {key: value for key, value in os.environ.items() if not key.startswith("OTEL_")}
    env.update(
        OTEL_EXPORTER_OTLP_LOGS_ENDPOINT=f"http://127.0.0.1:{port}/logs",
        OTEL_EXPORTER_OTLP_TRACES_ENDPOINT=f"http://127.0.0.1:{port}/traces",
        OTEL_EXPORTER_OTLP_LOGS_HEADERS="x-logs-only=log-fixture",
        OTEL_EXPORTER_OTLP_TRACES_HEADERS="x-traces-only=trace-fixture",
        OTEL_EXPORTER_OTLP_LOGS_TIMEOUT="250",
        OTEL_EXPORTER_OTLP_TRACES_TIMEOUT="400",
    )
    result = subprocess.run([binary, mode], env=env, capture_output=True, timeout=30)
    assert result.returncode == 0, (mode, result.returncode, result.stderr)
    assert b"captured" in result.stderr and b"checkout" in result.stderr
    assert b"payment-secret" not in result.stderr and b"log-fixture" not in result.stderr
    assert b"trace-fixture" not in result.stderr


def main():
    binary, = sys.argv[1:]
    with HTTPServer(("127.0.0.1", 0), Collector) as server:
        server.requests = []
        port = server.server_port
        worker = threading.Thread(target=server.serve_forever)
        worker.start()
        try:
            run(binary, port, "live")
        finally:
            server.shutdown()
            worker.join()
        assert len(server.requests) == 2, server.requests
        decoded = {}
        for path, headers, body in server.requests:
            headers = {key.lower(): value for key, value in headers.items()}
            assert headers["content-type"] == "application/x-protobuf"
            assert b"payment-secret" not in body
            if path == "/logs":
                assert headers["x-logs-only"] == "log-fixture" and "x-traces-only" not in headers
            elif path == "/traces":
                assert headers["x-traces-only"] == "trace-fixture" and "x-logs-only" not in headers
            decoded[path] = check_payload(body)
        log, span = decoded["/logs"], decoded["/traces"]
        assert one(nested(log, 5), 1) == b"captured"
        assert one(log, 2) == 13 and one(log, 3) == b"warn"
        assert one(span, 5) == b"checkout"
        assert one(log, 9) == one(span, 1) == bytes.fromhex("102030405060708090a0b0c0d0e0f001")
        assert one(log, 10) == one(span, 2) and len(one(span, 2)) == 8
        assert one(span, 4) == bytes.fromhex("1020304050607080")
        assert uint(one(log, 8)) == 1 and uint(one(span, 16)) == 0x301
        assert one(nested(span, 15), 3) == 1
        assert 0 < uint(one(span, 7)) <= uint(one(log, 1)) <= uint(one(span, 8))
        log_fields = attributes(log, 6)
        span_fields = attributes(span, 9)
        for app_fields in (log_fields, span_fields):
            assert one(app_fields[b"log.target"], 1) == b"shop.payment"
            assert one(app_fields[b"channel"], 1) == b"app"
            assert one(app_fields[b"request_id"], 1) == b"r1"
            assert b"private" not in app_fields
        assert one(log_fields[b"amount"], 1) == b"18446744073709551615"
        assert struct.unpack("<d", one(log_fields[b"nonfinite"], 4)) == (math.inf,)
        assert one(span_fields[b"log.duration_ns"], 3) > 0
    with socket.socket() as unavailable:
        unavailable.bind(("127.0.0.1", 0))
        run(binary, unavailable.getsockname()[1], "unavailable")
    print("OTLP loopback decoded one correlated log and completed span, then verified unavailable shutdown.")


if __name__ == "__main__":
    main()
