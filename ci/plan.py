"""Turns ci/task.json into the builds, looks and tests of one run.

app        optional: commit whose app is built (loom, or a branch that changes Swift), and looked at when there are scenarios
after_app  optional: a second app for "after", when the branch changes Swift
pages      optional: a branch commit whose page documents are laid over those of app for "after", as a change since pages_base
tests      optional: commit: packages whose tests are run; "<package>@<commit>" with the Sources of the package from that commit
page_tests optional: package: commits, all with the same Loom, whose tests <page>.test.loom are run
systems    optional: only these
"""
import json
import re
from pathlib import Path

ROOTS = {"windows-2022": "D:", "ubuntu-24.04": "/home/runner/w"}

task = json.loads(Path("ci/task.json").read_text(encoding="utf-8"))
before = task.get("app")
after = task.get("after_app") or before
tests, page_tests = task.get("tests", {}), task.get("page_tests", {})
for sha in filter(None, (before, after, task.get("pages"), task.get("pages_base"), *tests, *(sha for commits in page_tests.values() for sha in commits))):
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise SystemExit(f"{sha} is not a full commit id")
for name in (*page_tests, *(name for packages in tests.values() for name in packages)):
    if not re.fullmatch(r"\w+(@[0-9a-f]{40})?", name):
        raise SystemExit(f"{name} is not the name of a package")
systems = [name for name in task.get("systems", ROOTS) if name in ROOTS]
builds = [{"os": name, "root": ROOTS[name], "sha": sha, "short": sha[:8]} for sha in dict.fromkeys(filter(None, (before, after))) for name in systems]
looks = [{"os": name, "root": ROOTS[name], "before": before, "after": after} for name in systems if before and task.get("scenarios")]
suites = [{"os": name, "root": ROOTS[name], "sha": sha, "short": sha[:8] + (" with old sources" if "@" in package else ""), "package": package, "name": package.split("@")[0]} for sha, packages in tests.items() for package in packages for name in systems]
page_suites = [{"os": name, "root": ROOTS[name], "sha": commits[0], "commits": " ".join(commits), "package": package} for package, commits in page_tests.items() for name in systems]
for name, jobs in (("builds", builds), ("looks", looks), ("tests", suites), ("page_tests", page_suites)):
    print(f"{name}={json.dumps(jobs)}")
