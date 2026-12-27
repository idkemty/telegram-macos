"""Turns ci/task.json into the builds, looks and tests of one run.

app        optional: commit whose app is built (loom, or a branch that changes Swift), and looked at when there are scenarios
after_app  optional: a second app for "after", when the branch changes Swift
pages      optional: a branch commit whose page documents are laid over those of app for "after", as a change since pages_base
helper_change optional: [package, helper, before, after]: also builds this helper of app with the change between two commits, for "after"
variants   optional: name: files of ci/patches laid over app before it is built, "loom-..." over its Loom; each one is an app of its own
fields     optional: true takes pictures of the text fields of app and of each variant in real windows, on Linux
document   optional: true opens ci/document.md in real windows of both apps, on Linux
tests      optional: commit: packages whose tests are run; "<package>@<commit>" with the Sources of the package from that commit,
           "<package>/lean" built without the engine
cargo_tests optional: with /lean also the tests of rust/app whose names contain this
page_tests optional: package or package/page: commits, all with the same Loom, whose tests <page>.test.loom are run; of one page and two
           commits also the new tests on the old page
lints      optional: commits that tools/lint-deps and tools/lint-loom-check are run on, on Linux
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
helper = task.get("helper_change") or []
if helper and (len(helper) != 4 or not all(re.fullmatch(r"\w+", name) for name in helper[:2])):
    raise SystemExit(f"{helper} is not a package, a helper and two commits")
for sha in filter(None, (*helper[2:], before, after, task.get("pages"), task.get("pages_base"), *tests, *(sha for commits in page_tests.values() for sha in commits), *task.get("lints", []))):
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise SystemExit(f"{sha} is not a full commit id")
for name in (*(name.split("/")[0] for name in page_tests), *(name for packages in tests.values() for name in packages)):
    if not re.fullmatch(r"\w+(/lean)?(@[0-9a-f]{40})?", name):
        raise SystemExit(f"{name} is not the name of a package")
cargo = task.get("cargo_tests", "")
if not re.fullmatch(r"\w*", cargo):
    raise SystemExit(f"{cargo} is not a part of a test's name")
variants = task.get("variants", {})
if len(variants) > 2 or not all(re.fullmatch(r"\w+", name) and all(re.fullmatch(r"(telegram|loom)-\w+\.patch", file) for file in files) for name, files in variants.items()):
    raise SystemExit(f"{variants} are not at most two names with patches")
systems = [name for name in task.get("systems", ROOTS) if name in ROOTS]
builds = [{"os": name, "root": ROOTS[name], "sha": sha, "short": sha[:8], "helper": " ".join(helper) if sha == before else "", "key": sha, "patches": ""} for sha in dict.fromkeys(filter(None, (before, after))) for name in systems]
builds += [{"os": name, "root": ROOTS[name], "sha": before, "short": f"{before[:8]} {variant}", "helper": "", "key": f"{variant}-{before}", "patches": " ".join(files)} for variant, files in variants.items() for name in systems]
fields = [{"os": "ubuntu-24.04", "root": ROOTS["ubuntu-24.04"], "names": " ".join(["before", *variants]), "first": before, **{place: f"{variant}-{before}" for place, variant in zip(("second", "third"), variants)}}] if task.get("fields") else []
looks = [{"os": name, "root": ROOTS[name], "before": before, "after": after, "scenarios": bool(task.get("scenarios")), "document": bool(task.get("document"))} for name in systems if before and (task.get("scenarios") or task.get("document"))]
suites = [{"os": name, "root": ROOTS[name], "sha": sha, "short": sha[:8] + (" with old sources" if "@" in package else ""), "package": package, "name": package.split("@")[0].replace("/", " "), "cargo": cargo} for sha, packages in tests.items() for package in packages for name in systems]
page_suites = [{"os": name, "root": ROOTS[name], "sha": commits[0], "commits": " ".join(commits), "package": package, "name": package.replace("/", " ")} for package, commits in page_tests.items() for name in systems]
lints = [{"os": "ubuntu-24.04", "root": ROOTS["ubuntu-24.04"], "sha": task["lints"][0], "commits": " ".join(task["lints"])}] if task.get("lints") else []
for name, jobs in (("builds", builds), ("looks", looks), ("fields", fields), ("tests", suites), ("page_tests", page_suites), ("lints", lints)):
    print(f"{name}={json.dumps(jobs)}")
