#!/usr/bin/env python3
"""Import the checkout and run the headless Godot suites on a local machine."""
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SUITES = {
    "rules": "Match rules passed",
    "motion": "Continuous motion passed",
    "gameplay": "match history and isolated practice passed",
}


def run(engine, *args, expected=None):
    result = subprocess.run(
        [engine, "--headless", *args], cwd=ROOT, timeout=240,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace",
    )
    log = result.stdout
    # Godot may log a script failure without setting a failing exit code.
    if result.returncode or "SCRIPT ERROR:" in log or (expected and expected not in log):
        print(log, file=sys.stderr)
        raise SystemExit(f"Godot failed during {' '.join(args)}")
    if expected:
        print(log.strip())


def main():
    engine = os.getenv("GODOT") or shutil.which("godot")
    if not engine and sys.platform == "darwin":
        engine = "/Applications/Godot.app/Contents/MacOS/Godot"
    if not engine or not shutil.which(engine):
        raise SystemExit("Install Godot 4.7.2 Standard and set GODOT to the executable.")
    print("Importing the project...", flush=True)
    run(engine, "--import")
    for name, marker in SUITES.items():
        print(f"Running {name}...", flush=True)
        run(engine, "--script", f"tests/{name}.gd", expected=marker)
    print("All three Godot suites passed.")


if __name__ == "__main__":
    try:
        main()
    except subprocess.TimeoutExpired as error:
        print(error.stdout.decode(errors="replace") if error.stdout else "", file=sys.stderr)
        raise SystemExit("Godot timed out. Check the last import or assertion above.") from error
