"""Turns ci/task.json into the builds and looks of one run.

app        commit whose app is built (loom, or a branch that changes Swift)
after_app  optional: a second app for "after", when the branch changes Swift
pages      optional: a branch commit whose page documents are laid over those of app for "after"
"""
import json
import re
from pathlib import Path

ROOTS = {"windows-2022": "D:", "ubuntu-24.04": "/home/runner/w"}

task = json.loads(Path("ci/task.json").read_text(encoding="utf-8"))
before, after = task["app"], task.get("after_app") or task["app"]
for sha in (before, after, task.get("pages") or before):
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise SystemExit(f"{sha} is not a full commit id")
systems = [name for name in task.get("systems", ROOTS) if name in ROOTS]
builds = [{"os": name, "root": ROOTS[name], "sha": sha, "short": sha[:8]} for sha in dict.fromkeys((before, after)) for name in systems]
print("builds=" + json.dumps(builds))
print("looks=" + json.dumps([{"os": name, "root": ROOTS[name], "before": before, "after": after} for name in systems]))
