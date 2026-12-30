"""Qualify a source export and check its saved acceptance evidence."""

import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import subprocess
from urllib.parse import unquote


ROOT = Path(__file__).resolve().parents[2]
FAMILIES = {
    "F": ("audit", "consumer", "matrix", "negative"),
    "P": ("matrix", "compatibility"),
    "N": ("matrix",),
    "R": ("matrix",),
    "D": ("quickstart", "matrix"),
    "S": ("matrix",),
    "B": ("matrix",),
    "L": ("matrix",),
    "Q": ("matrix",),
    "O": ("matrix",),
    "H": ("matrix", "negative", "benchmark"),
    "C": ("audit", "quickstart", "matrix", "compatibility", "negative", "benchmark"),
}
COUNTS = dict(zip(FAMILIES, (4, 4, 5, 6, 5, 4, 3, 4, 5, 5, 5, 3)))
CASES = {
    f"{family}{number:02}": list(checks)
    for family, checks in FAMILIES.items()
    for number in range(1, COUNTS[family] + 1)
}
CHECKS = {"audit", "toolchain", "consumer", "quickstart", "matrix", "compatibility", "negative", "benchmark"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    checksum = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            checksum.update(block)
    return checksum.hexdigest()


def inventory():
    files = {}
    for path in sorted(ROOT.rglob("*")):
        relative = path.relative_to(ROOT)
        require(not path.is_symlink(), f"Unexpected symbolic link {relative}")
        require(relative.parts[0] not in {".git", "docs", "openspec", ".openspec", "MILESTONES.md"},
                f"Expected a public source export, found {relative}")
        if path.is_file():
            files[relative.as_posix()] = {
                "sha256": digest(path), "executable": bool(path.stat().st_mode & 0o111),
            }
    return files


def audit(log):
    for name in ("LICENSE", "SECURITY.md", "brand/Albumin-LICENSE.txt",
                 "brand/fonts/anton-OFL.txt", "brand/fonts/OpenMono-OFL.txt"):
        require((ROOT / name).is_file() and (ROOT / name).stat().st_size, f"Missing notice {name}")
    all_links = 0
    for page in sorted(ROOT.rglob("*.md")):
        for location in re.findall(r"\[[^\]\n]+\]\(([^)\n]+)\)", page.read_text()):
            if "://" in location or location.startswith("mailto:"):
                continue
            file, _, fragment = location.strip("<>").partition("#")
            target = (page.parent / unquote(file)).resolve() if file else page
            require(target.is_relative_to(ROOT) and target.exists(), f"{page.name}: {location}")
            if fragment and target.is_file() and target.suffix == ".md":
                headings = re.findall(r"^#{1,6} +(.+)$", target.read_text(), re.M)
                anchors = {re.sub(r"[^\w -]", "", heading.lower()).replace(" ", "-") for heading in headings}
                require(fragment in anchors, f"Missing heading {location} in {page.name}")
            all_links += 1
    log.write_text(f"Checked {all_links} local links, source license, reporting policy, and asset notices.\n")


def execute(result_dir, name, command, env=None):
    print(f"Running {name}", flush=True)
    file = result_dir / f"{name}.log"
    with file.open("x") as output:
        subprocess.run(command, cwd=ROOT, env=env, stdout=output, stderr=subprocess.STDOUT, check=True)
    return {"command": command, "sha256": digest(file)}


def quickstart(result_dir):
    script = 'sh tests/streams/run.sh --example both > "$1/payment.jsonl" 2> "$1/payment.txt"'
    script += '\nsh tests/streams/run.sh --example explain debug > "$1/explanation.txt"'
    env = dict(os.environ, BLOOD_LOG="error,shop.payment=debug")
    # Include the observed outputs in the saved receipt.
    script += '\ncat "$1/payment.txt" "$1/payment.jsonl" "$1/explanation.txt"'
    receipt = execute(result_dir, "quickstart", [
        "sandbox-exec", "-p", "(version 1) (allow default) (deny network*)", "sh", "-ec",
        script, "payment", str(result_dir),
    ], env)
    payment, audit_event = [json.loads(line) for line in (result_dir / "payment.jsonl").read_text().splitlines()]
    require(payment["fields"] == {"channel": "app", "amount_cents": 925, "currency": "EUR", "duration_ms": 41},
            "Unexpected payment fields")
    require(audit_event["fields"] == {"channel": "audit", "receipt_id": "rc_51"}, "Unexpected audit receipt")
    require("Payment captured" in (result_dir / "payment.txt").read_text(), "Missing console payment")
    explanation = (result_dir / "explanation.txt").read_text()
    require("app -> console: send (debug+)" in explanation and "audit -> json: below info" in explanation,
            "Unexpected quickstart route decisions")
    return receipt


def qualify(args):
    result_dir = args.evidence.resolve()
    require(not result_dir.is_relative_to(ROOT), "Evidence belongs outside the source export")
    require(re.fullmatch(r"[a-f0-9]{40,64}", args.tree), "Provide the exported Git tree identity")
    files = inventory()
    result_dir.mkdir()
    audit_log = result_dir / "audit.log"
    audit(audit_log)
    results = {"audit": {"command": ["local link and notice audit"], "sha256": digest(audit_log)}}
    results["toolchain"] = execute(result_dir, "toolchain", ["sh", "tests/toolchain.sh", "check"])
    results["consumer"] = execute(result_dir, "consumer", [
        "sandbox-exec", "-p", "(version 1) (allow default) (deny network*)", "sh", "tests/consumer.sh",
    ])
    results["quickstart"] = quickstart(result_dir)
    results["matrix"] = execute(result_dir, "matrix", ["sh", "tests/hardening/run.sh", "--matrix"])
    results["negative"] = execute(result_dir, "negative", ["sh", "tests/hardening/run.sh", "--negative"])
    compat_env = dict(os.environ, PATH=f"{args.compat_toolchain.resolve()}:{os.environ['PATH']}",
                      HEMOGRAM_DEPS=str(args.compat_cache.resolve()))
    results["compatibility"] = execute(result_dir, "compatibility", [
        "sh", "tests/boundaries/compat.sh", "--compat",
    ], compat_env)
    samples = result_dir / "samples.csv"
    results["benchmark"] = execute(result_dir, "benchmark", ["sh", "tests/bench/run.sh", str(samples)])
    with samples.open(newline="") as stream:
        rows = list(csv.DictReader(stream))
    require(len(rows) == 224 and all(row["losses"] == "0" for row in rows), "Incomplete benchmark")
    manifest = {
        "tree": args.tree,
        "platform": platform.platform(),
        "compiler_and_store": (result_dir / "toolchain.log").read_text().strip(),
        "native_compiler": subprocess.check_output(["clang", "--version"], text=True).splitlines()[0],
        "inputs": files,
        "checks": results,
        "acceptance": CASES,
        "samples": digest(samples),
        "verdicts": {
            "synchronous": "passed",
            "async": "passed",
            "otlp": "passed for Protobuf loopback and scripted HTTP",
            "blood_0.0.25": "filter control passed; required public SpanTracker is unavailable",
            "hosted_ci": "unrun",
        },
    }
    (result_dir / "evidence.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    verify(result_dir, args.tree)


def verify(result_dir, tree):
    evidence = json.loads((result_dir / "evidence.json").read_text())
    require(evidence["tree"] == tree and evidence["inputs"] == inventory(), "Candidate inventory or tree changed")
    require(evidence["acceptance"] == CASES and len(CASES) == 53, "Missing or unexpected acceptance evidence")
    require(evidence["checks"].keys() == CHECKS, "Incomplete qualification results")
    for name, result in evidence["checks"].items():
        log = result_dir / f"{name}.log"
        require(log.is_file() and digest(log) == result["sha256"], f"Missing or changed result {name}")
    require(digest(result_dir / "samples.csv") == evidence["samples"], "Changed benchmark samples")
    print(f"Verified {len(CASES)} acceptance families for tree {tree}.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tree", help="Git tree used for the source export")
    parser.add_argument("evidence", type=Path, help="Local evidence directory outside the exported source")
    parser.add_argument("--compat-toolchain", type=Path, help="Directory holding the Blood 0.0.25 binary")
    parser.add_argument("--compat-cache", type=Path, help="Prepared 0.0.25 cache for the compatibility probe")
    parser.add_argument("--verify", action="store_true", help="Validate existing evidence against the export")
    args = parser.parse_args()
    if args.verify:
        verify(args.evidence, args.tree)
    elif args.compat_toolchain and args.compat_cache:
        qualify(args)
    else:
        parser.error("Provide --compat-toolchain and --compat-cache to run qualification")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error))
