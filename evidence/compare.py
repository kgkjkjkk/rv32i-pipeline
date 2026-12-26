"""Compare only matched random seeds. Directed cases have separate totals."""
import json
from pathlib import Path

data = json.loads(Path(__file__).with_name("g5-summary.json").read_text())
coverage = data["coverage"]
assert sum(coverage["instructions"].values()) == coverage["normal"]
rows = list(coverage["seeds"].values())
n = sum(x["C"] for x in rows)
ref = sum(x["reference_cycles"] for x in rows)
pipe = sum(x["pipeline_cycles"] for x in rows)
print(f"seeds={len(rows)} retired/core={n}")
print(f"reference={ref} CPI={ref/n:.3f}")
print(f"pipeline={pipe} CPI={pipe/n:.3f}")
print(f"cycle reduction={1-pipe/ref:.2%}")
