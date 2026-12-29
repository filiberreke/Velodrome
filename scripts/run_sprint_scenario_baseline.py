#!/usr/bin/env python3
"""Run all 39 sprint acceptance scenarios; failures are valid baseline results.

Exit 0: all pass. Exit 1: scenario failures. Exit 2: invalid/incomplete execution.
Only a complete, validated report may be used for pass/fail counts.
"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1] / "game")
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--output", type=Path, default=Path("/tmp/velodrome-sprint-scenarios.json"))
    parser.add_argument("--source-commit", default="unspecified")
    parser.add_argument("--timeout", type=float, default=300.0)
    args = parser.parse_args()
    output = args.output.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    output.unlink(missing_ok=True)  # A previous report cannot hide a failed run.
    log_path = output.with_suffix(".log")
    try:
        with tempfile.TemporaryDirectory(prefix="velodrome-baseline-") as temporary:
            env = dict(os.environ, XDG_DATA_HOME=temporary + "/data", XDG_CONFIG_HOME=temporary + "/config",
                       VELODROME_SCENARIO_REPORT=str(output), VELODROME_BASELINE_COMMIT=args.source_commit)
            process = subprocess.run([args.godot, "--headless", "--path", str(args.project.resolve()),
                                      "--script", "res://tests/test_sprint_scenario_catalogue.gd"],
                                     env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                     text=True, timeout=args.timeout)
        log_path.write_text(process.stdout)
        if "SCRIPT ERROR:" in process.stdout or "ERROR:" in process.stdout:
            raise ValueError("Godot reported a script or resource error; see " + str(log_path))
        report = json.loads(output.read_text())
        expected = {f"{lap}.{n}" for lap in range(1, 4) for n in range(1, 9)}
        expected |= {f"A{n}" for n in range(1, 10)} | {f"B{n}" for n in range(1, 7)}
        rows = report["scenarios"]
        if len(rows) != 39 or {row["id"] for row in rows} != expected:
            raise ValueError("Not all 39 unique scenarios executed")
        for row in rows:
            variants = row["variants"]
            if not variants or any(type(v["passed"]) is not bool for v in variants):
                raise ValueError("Empty or invalid scenario " + row["id"])
            if row["passed"] != all(v["passed"] for v in variants):
                raise ValueError("Inconsistent scenario status " + row["id"])
            if row["passed_variants"] != sum(v["passed"] for v in variants) or row["total_variants"] != len(variants):
                raise ValueError("Inconsistent variant counts " + row["id"])
        passed = sum(row["passed"] for row in rows)
        variants = sum(len(row["variants"]) for row in rows)
        passed_variants = sum(row["passed_variants"] for row in rows)
        if (report["scenario_count"], report["passed_scenarios"], report["failed_scenarios"],
            report["variant_count"], report["passed_variants"], report["failed_variants"]) != (
                39, passed, 39 - passed, variants, passed_variants, variants - passed_variants):
            raise ValueError("Inconsistent report totals")
        expected_exit = 0 if passed == 39 else 1
        if process.returncode != expected_exit:
            raise ValueError(f"Unexpected Godot exit {process.returncode}")
        for row in rows:
            print(f'{row["id"]:>3} {"PASS" if row["passed"] else "FAIL"} '
                  f'{row["passed_variants"]}/{row["total_variants"]} {row["title"]}')
        print(f"\n{passed}/39 scenarios pass; {39 - passed} fail. "
              f"{passed_variants}/{variants} variants pass.")
        print(f"Report: {output}\nLog: {log_path}")
        return expected_exit
    except (OSError, ValueError, KeyError, TypeError, subprocess.TimeoutExpired) as error:
        print(f"INCOMPLETE BASELINE: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
