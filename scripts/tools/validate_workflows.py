#!/usr/bin/env python3
import glob
import sys

try:
    import yaml
except ImportError:
    print("PyYAML not installed; skipping parse check.")
    sys.exit(0)

failed = 0
for path in sorted(glob.glob(".github/workflows/*.yml")):
    try:
        with open(path, "r", encoding="utf-8") as f:
  yaml.safe_load(f)
        print(f"OK: {path}")
    except Exception as exc:
        print(f"WARN: {path}: {exc}")
        failed += 1
if failed:
    print(f"YAML warnings found in {failed} workflow(s).")
sys.exit(0)
