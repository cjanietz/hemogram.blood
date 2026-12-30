import errno
import json
import os
import pty
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path


LEVELS = ["trace", "debug", "info", "warn", "error"]
COLORS = [b"90", b"36", b"32", b"33", b"31", b"32"]
UNUSUAL = 'quoted "\\\r\n\x00\x1bGrüße'


def unique_fields(pairs):
    fields = dict(pairs)
    if len(fields) != len(pairs):
        raise ValueError(f"duplicate JSON keys in {pairs}")
    return fields


def objects(payload):
    assert b"\x1b" not in payload
    return [json.loads(line, object_pairs_hook=unique_fields) for line in payload.splitlines()]


def environment(**changes):
    env = dict(os.environ, TERM="xterm-256color")
    for name in ("NO_COLOR", "BLOOD_LOG"):
        env.pop(name, None)
    return env | changes


def run(executable, mode, env, terminal=False):
    if not terminal:
        result = subprocess.run([executable, mode], env=env, capture_output=True, check=True, timeout=15)
        return result.stdout, result.stderr

    reader, writer = pty.openpty()
    try:
        with ThreadPoolExecutor(max_workers=1) as pool:
            output = pool.submit(read_terminal, reader)
            try:
                result = subprocess.run([executable, mode], env=env, stdout=subprocess.PIPE, stderr=writer, check=True, timeout=15)
            finally:
                os.close(writer)
            return result.stdout, output.result().replace(b"\r\n", b"\n")
    finally:
        os.close(reader)


def read_terminal(reader):
    output = bytearray()
    while True:
        try:
            chunk = os.read(reader, 4096)
        except OSError as error:
            if error.errno != errno.EIO:
                raise
            break
        if not chunk:
            break
        output.extend(chunk)
    return bytes(output)


def check_sample(stdout, stderr, colored):
    lines = stderr.splitlines()
    assert len(lines) == 6 and stderr.count(b"\n") == 6, stderr
    assert b"\r" not in stderr and b"\0" not in stderr
    for i, line in enumerate(lines):
        codes = re.findall(rb"\x1b\[([0-9]+)m", line)
        if colored:
            assert codes == [COLORS[i], b"0"], line
            label = (LEVELS + ["info"])[i].upper().encode().ljust(5)
            assert b"\x1b[" + COLORS[i] + b"m" + label + b"\x1b[0m" in line, line
            assert line.count(b"\x1b") == 2, line
        else:
            assert b"\x1b" not in line, line
    records = objects(stdout)
    assert len(records) == 6 and stdout.count(b"\n") == 6, stdout
    for level, record in zip(LEVELS, records):
        assert record["level"].lower() == level and record["kind"] == "event", record
        assert record["target"] == record["msg"] == UNUSUAL, record
        assert record["fields"] == {"channel": "app", UNUSUAL: UNUSUAL}, record
    record = records[-1]
    assert "target" not in record and record["msg"] == "types", record
    assert record["fields"] == {
        "channel": "app", "signed": -(2**63), "unsigned": 2**64 - 1,
        "finite": 0.125, "nan": None, "positive": None, "negative": None, "settled": True,
    }, record
    assert type(record["fields"]["settled"]) is bool
    assert re.fullmatch(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z", record["ts"]), record
    golden = Path(__file__).with_name("types.jsonl").read_bytes()
    assert stdout.splitlines(keepends=True)[-1] == golden, stdout.splitlines()[-1]


def check_payment(payment):
    stdout, stderr = run(payment, "both", environment())
    records = objects(stdout)
    assert len(records) == 2 and len(stderr.splitlines()) == 1, (stdout, stderr)
    assert b"Payment captured" in stderr and b"duration_ms" not in stderr
    assert records[0]["fields"] == {"channel": "app", "amount_cents": 925, "currency": "EUR", "duration_ms": 41}
    assert records[1]["fields"] == {"channel": "audit", "receipt_id": "rc_51"}
    assert [record["msg"] for record in records] == ["Payment captured", "Receipt issued"]
    for mode, counts in (("console", (0, 1)), ("json", (2, 0))):
        output, console = run(payment, mode, environment())
        assert (len(objects(output)), len(console.splitlines())) == counts
    data, console = run(payment, "data", environment())
    assert data == b"payment-result=accepted\n" and b"Payment captured" in console
    for directive, count in (("warn,shop.payment.gateway=debug", 0), ("", 1), ("unknown", 1), ("shop.payment.gateway=debug", 1)):
        output, console = run(payment, "both", environment(BLOOD_LOG=directive))
        actual = [{key: value for key, value in item.items() if key != "ts"} for item in objects(output)]
        expected = [{key: value for key, value in item.items() if key != "ts"} for item in records]
        assert actual == expected and len(console.splitlines()) == count, (directive, output, console)
    output, console = run(payment, "explain", environment(BLOOD_LOG="warn,shop.payment.gateway=debug"))
    assert console == b"" and b"app -> console: below warn" in output and b"audit -> json: send" in output
    for env, expected in ((environment(), b"send (debug+)"), (environment(BLOOD_LOG=""), b"below info")):
        explain = subprocess.run([payment, "explain", "debug"], env=env, capture_output=True, check=True, timeout=15)
        assert b"app -> console: " + expected in explain.stdout and not explain.stderr


def check_pressure(probe, full):
    reader, writer = os.pipe()
    try:
        if full:
            os.set_blocking(writer, False)
            for data in (b"p" * 4096, b"p"):
                try:
                    while True:
                        os.write(writer, data)
                except BlockingIOError:
                    pass
        else:
            os.close(reader)
            reader = None
        result = subprocess.run([probe, "pressure"], stdout=writer, stderr=subprocess.PIPE, timeout=15)
        assert result.returncode == 0, (full, result.returncode, result.stderr)
        assert b"shop: both" in result.stderr and b"shop: console only" in result.stderr
        assert b"failures=1,1,2\n" in result.stderr, result.stderr
    finally:
        os.close(writer)
        if reader is not None:
            os.close(reader)


def check_concurrent(probe):
    expected = {(worker, item) for worker in range(1, 5) for item in range(16)}
    for redirected in (False, True):
        if redirected:
            with tempfile.TemporaryFile() as output:
                result = subprocess.run([probe, "concurrent"], stdout=output, stderr=subprocess.PIPE, check=True, timeout=15)
                output.seek(0)
                records = objects(output.read())
        else:
            result = subprocess.run([probe, "concurrent"], capture_output=True, check=True, timeout=15)
            records = objects(result.stdout)
        assert len(records) == len(expected) and len(result.stderr.splitlines()) == len(expected)
        assert {(r["fields"]["worker"], r["fields"]["item"]) for r in records} == expected
        for record in records:
            assert record["msg"] == f'{record["fields"]["worker"]}:' + "x" * 8192
        console = re.compile(rb" workers: ([1-4]):x{8192} channel=app worker=([1-4]) item=([0-9]+)$")
        actual = set()
        for line in result.stderr.splitlines():
            match = console.search(line)
            assert match and match[1] == match[2], line[:100]
            actual.add((int(match[2]), int(match[3])))
        assert actual == expected


if __name__ == "__main__":
    sample = sys.argv[1]
    for mode, terminal, env, colored in (
        ("auto", False, environment(), False),
        ("auto", True, environment(), True),
        ("auto", True, environment(NO_COLOR=""), True),
        ("auto", True, environment(NO_COLOR="1"), False),
        ("auto", True, environment(TERM="dumb"), False),
        ("always", False, environment(NO_COLOR="1", TERM="dumb"), True),
        ("never", True, environment(), False),
    ):
        check_sample(*run(sample, mode, env, terminal), colored)
    print("Stream formatting and terminal color passed")
    check_payment(sys.argv[2])
    print("Payment modes, environment overrides, and explanations passed")
    check_pressure(sample, full=False)
    check_pressure(sample, full=True)
    check_concurrent(sample)
    print("Closed and full pipes plus concurrent and redirected output passed")
