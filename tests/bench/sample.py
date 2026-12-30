"""Validate release workloads and record repeat measurements as CSV."""
import csv
import json
import subprocess
import sys
from dataclasses import dataclass


@dataclass(frozen=True)
class Case:
    name: str
    mode: str
    routes: int = 1
    outputs: int = 1
    calls: int = 2000
    callers: int = 1
    size: int = 0


CASES = (
    Case("disabled", "guard", routes=0, calls=400_000),
    Case("filtered", "filter", calls=80_000),
    Case("filtered-32", "filter", routes=32, calls=20_000),
    Case("enabled", "event"),
    Case("project-24", "event", size=24),
    Case("project-1024", "event", size=1024),
    Case("project-32-routes", "event", routes=32, size=24),
    Case("fanout-8", "event", routes=8, outputs=8, calls=1000, size=24),
    Case("contended-4", "event", callers=4, calls=1000, size=24),
    Case("text", "text", size=24),
    Case("json", "json", size=24),
    Case("span-pairs", "span", calls=1000),
    Case("queue-1", "queue", size=24),
    Case("queue-4", "queue", callers=4, calls=1000, size=24),
)


def run(binary, case, variant):
    command = [binary, case.mode, variant, str(case.routes), str(case.outputs), str(case.calls),
               str(case.callers), str(case.size)]
    result = subprocess.run(command, capture_output=True, timeout=30)
    markers = [line for line in result.stdout.splitlines() if line.startswith(b"measurement,")]
    assert result.returncode == 0 and len(markers) == 1, (
        case.name, variant, result.returncode, result.stdout[-500:], result.stderr[-500:]
    )
    elapsed, admission, count, losses = map(int, markers[0].decode().split(",")[1:])
    expected = case.calls * case.callers * case.outputs
    if case.mode in ("guard", "filter"):
        expected = 0
    if case.mode == "span":
        expected *= 2
    assert (count, losses) == (expected, 0)
    assert 0 < elapsed and (0 < admission <= elapsed if case.mode == "queue" and variant == "routed" else admission == 0)
    if case.mode in ("text", "json"):
        stdout = [line for line in result.stdout.splitlines() if not line.startswith(b"measurement,")]
        stderr = result.stderr.splitlines()
        lines, unused = (stdout, stderr) if case.mode == "json" and variant == "routed" else (stderr, stdout)
        assert len(lines) == expected and not unused, (case.name, variant, lines[:2], unused[:2])
        for line in lines:
            assert b"private-fixture" not in line
            if case.mode == "json":
                record = json.loads(line)
                assert record["level"] == "info" and record["kind"] == "event"
                assert record["msg"] == "payment accepted" and record["target"] == "bench.payment"
                assert record["fields"] == {"channel": "app", "value": "v" * case.size}
            else:
                for value in (b"INFO", b"bench.payment", b"payment accepted", b"channel=app", b"value=" + b"v" * case.size):
                    assert value in line, (value, line)
    else:
        assert not result.stderr, result.stderr[-500:]
    return elapsed, admission, count, losses


def main():
    binary, = sys.argv[1:]
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(("case", "variant", "sample", "routes", "outputs", "callers", "calls_per_caller", "field_bytes",
                     "elapsed_ns", "admission_ns", "records", "losses"))
    for case in CASES:
        variants = ("direct", "routed")
        for sample in range(10):
            # Two warmups per variant, then alternate measurement order.
            for variant in variants if sample % 2 == 0 else variants[::-1]:
                result = run(binary, case, variant)
                if sample >= 2:
                    writer.writerow((case.name, variant, sample - 1, case.routes, case.outputs, case.callers,
                                     case.calls, case.size, *result))


if __name__ == "__main__":
    main()
