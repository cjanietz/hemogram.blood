import json
import subprocess
import sys
import tempfile
from pathlib import Path


def read_lines(path):
    return [json.loads(line) for line in path.read_bytes().splitlines()]


with tempfile.TemporaryDirectory(prefix="hemogram-files-reopen.") as temporary:
    root = Path(temporary) / "logs"
    previous = {}
    for marker in ("first process", "second process"):
        result = subprocess.run([sys.argv[1], str(root), marker], capture_output=True, check=True, timeout=15)
        assert result.stderr == b""
        assert result.stdout.splitlines() == [b"app-file written=1 failed=0 retired=0", b"audit-file written=1 failed=0 retired=0"]
        for file in ("app.jsonl", "audit.jsonl"):
            path = root / file
            assert path.read_bytes().startswith(previous.get(file, b""))
            previous[file] = path.read_bytes()
    app = read_lines(root / "app.jsonl")
    audit = read_lines(root / "audit.jsonl")
    assert [r["msg"] for r in app] == [r["msg"] for r in audit] == ["first process", "second process"]
    assert all(r["target"] == "shop.payment" for r in app + audit)
    assert all(r["fields"] == {"channel": "app", "amount_cents": 925, "currency": "EUR"} for r in app)
    assert all(r["fields"] == {"channel": "audit", "receipt_id": "rc_51"} for r in audit)
    assert (root / "app.jsonl").stat().st_mode & 0o777 == 0o600
    assert {path.name for path in root.iterdir()} == {"app.jsonl", "audit.jsonl"}
print("Fresh-process app and audit reopen passed")
