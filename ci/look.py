"""look.py <folder> <pictures> [scenario ...]: runs each scenario of ci/scenarios.py with the old and the new pages.

For each run: a picture, the tree of what the window shows, the messages of the program and a line in summary.txt.
"""
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from scenarios import SCENARIOS

root, out = Path(sys.argv[1] + "/"), Path(sys.argv[2]).resolve()
task = json.loads((Path(__file__).parent / "task.json").read_text(encoding="utf-8"))
names = sys.argv[3:] or task["scenarios"]
WINDOWS = platform.system() == "Windows"
PROGRAM = "Telegram.exe" if WINDOWS else "Telegram"
out.mkdir(parents=True, exist_ok=True)


def app(side):
    folder = root / "app"
    return folder / PROGRAM if side == "after" and folder.is_dir() else root / "app-before" / PROGRAM


def texts(node, found):
    if isinstance(node, dict):
        if isinstance(node.get("text"), str) and node["text"].strip():
            found.append(node["text"].strip())
        for value in node.values():
            texts(value, found)
    elif isinstance(node, list):
        for value in node:
            texts(value, found)
    return found


def loom(value):
    """A Python value as a Loom literal."""
    if value is None or isinstance(value, bool):
        return {None: "nil", True: "true", False: "false"}[value]
    if isinstance(value, dict):
        return "[" + ", ".join(f"{json.dumps(key)}: {loom(one)}" for key, one in value.items()) + "]" if value else "[:]"
    if isinstance(value, list):
        return "[" + ", ".join(map(loom, value)) + "]"
    return json.dumps(value, ensure_ascii=False)


def supply(folder, data):
    """Declares the states that need data which the made-up account lacks with that data."""
    for file, states in data.items():
        place = folder / Path(file).name
        text = place.read_text(encoding="utf-8")
        for old, new in states.get("replace", {}).items():
            if text.count(old) != 1:
                raise SystemExit(f"{file} has {text.count(old)} times {old}")
            text = text.replace(old, new)
        for name, value in states.items():
            if name == "replace":
                continue
            text, count = (re.subn(r"^meta host = .*\n", "", text, flags=re.M) if name == "without_host" else
                           re.subn(r"^requires .*\n", "requires account\n", text, flags=re.M) if name == "without_caller" else
                           re.subn(rf"^state {name} = .*$", lambda _: f"state {name} = {loom(value)}", text, flags=re.M))
            if count != 1 and name != "without_host":
                raise SystemExit(f"{file} has {count} states named {name}")
        place.write_text(text, encoding="utf-8", newline="\n")


def place_pages(side, data):
    """Compiles the changed pages with loom-screens of the build and puts them into the app, as a build does."""
    folder = app(side).parent
    changed = {line for line in (root / "changed.txt").read_text(encoding="utf-8").splitlines() if line}
    for name in sorted(changed | touched | {str(Path(file).parent.as_posix()) for file in data}):
        touched.add(name)
        target = Path(name).parts[3]
        places = [found.parent for ending in ("bundle", "resources") for found in folder.glob(f"**/*_{target}.{ending}/**/Loom/screens.json")]
        if len(places) != 1:
            raise SystemExit(f"The app of this system has {len(places)} folders with the pages of {target}")
        with tempfile.TemporaryDirectory() as work:
            pages, compiled = Path(work) / "Loom", Path(work) / "out" / "Loom"
            shutil.copytree(root / side / name, pages)
            supply(pages, {file: states for file, states in data.items() if Path(file).parent.as_posix() == name})
            tool = next(file for file in folder.glob("loom-screens*") if file.is_file() and file.suffix in ("", ".exe"))
            libraries = root / side / "packages/LoomTelegram/Sources/LoomTelegram/Resources/TelegramLibraries.json"
            done = subprocess.run([str(tool), str(pages), str(compiled), str(Path(work) / "cache"), str(libraries)], capture_output=True, text=True, encoding="utf-8", errors="replace")
            if done.returncode:
                raise SystemExit(f"{side} {name}: loom-screens ended with {done.returncode}\n{done.stdout[-1500:]}{done.stderr[-3000:]}")
            shutil.rmtree(places[0])
            shutil.copytree(compiled, places[0])


touched = set()


def controls(node, wanted, found):
    if isinstance(node, dict):
        if node.get("id") in wanted and node.get("visible", True):
            found.append(f"{node['id']}: {'disabled' if node.get('disabled') else 'enabled'}{', value ' + str(node['value']) if node.get('value') is not None else ''}, at {node.get('frame')}")
        for value in node.values():
            controls(value, wanted, found)
    elif isinstance(node, list):
        for value in node:
            controls(value, wanted, found)
    return found


# The window draws one frame per step, and an animation starts with the frame that sees the change. So one wait, however long, can show
# the state before the change, while the tree already has the final one.
SETTLE = ["--wait", "1", "--wait", "1"]


def run(name, side, steps, title):
    scenario = SCENARIOS[name]
    steps = [*steps, *([] if scenario.get("moving") else SETTLE)]
    home = Path(tempfile.mkdtemp())
    media = home / "sample"
    media.mkdir()
    for target, source in scenario.get("media", {}).items():
        shutil.copyfile(root / side / source if (root / side / source).is_file() else Path(__file__).parent / source, media / target)
    environment = dict(os.environ, TG_LOOM_SOURCE_ROOT="", **scenario.get("environment", {}))
    if not WINDOWS:
        environment |= {"HOME": str(home), "XDG_CONFIG_HOME": str(home / "config"), "XDG_DATA_HOME": str(home / "data"), "XDG_CACHE_HOME": str(home / "cache"), "LD_LIBRARY_PATH": str(app(side).parent)}
    file = out / title
    command = [app(side), "--root", home / "root", "--sample", media, "--day", "--size", scenario.get("size", "1000x800"), *steps, "--shot", f"{file}.png", "--tree", f"{file}.json"]
    place_pages(side, scenario.get("only_for_this_check", {}))
    try:
        done = subprocess.run([str(part) for part in command], capture_output=True, timeout=300, env=environment, cwd=home)
        status, messages = done.returncode, done.stdout + done.stderr
    except subprocess.TimeoutExpired as late:
        status, messages = "timeout", (late.stdout or b"") + (late.stderr or b"")
    messages = messages.decode("utf-8", "replace").replace(str(home), "<home>")
    file.with_suffix(".log").write_text(messages, encoding="utf-8")
    tree = {}
    try:
        tree = json.loads(file.with_suffix(".json").read_text(encoding="utf-8"))
        shown = list(dict.fromkeys(texts(tree, [])))
    except (OSError, ValueError) as problem:
        shown = [f"no tree: {problem}"]
    picture = file.with_suffix(".png").is_file()
    marks = [f"{'shows' if any(word in text for text in shown) else 'lacks'} {word!r}" for word in scenario.get("words", ())]
    line = f"{title}: exit {status}, picture {picture}; " + "; ".join(marks + controls(tree, scenario.get("controls", ()), []))
    print(line, "\n   ", " | ".join(shown)[:1500], flush=True)
    if status != 0 or not picture:
        print("\n".join("    " + text for text in messages.splitlines()[-15:]))
    shutil.rmtree(home, ignore_errors=True)
    return line, status == 0 and picture


def runs():
    for name in names:
        scenario = SCENARIOS[name]
        if "first" in scenario:
            yield name, "before", scenario["steps"][:scenario["first"]], f"{name}-0-start"
        for side in ("before", "after"):
            yield name, side, scenario["steps"], f"{name}-{side}"


results = [run(*one) for one in runs()]
(out / "summary.txt").write_text("\n".join([f"{platform.system()}, app {task.get('app', '')[:8]}, pages {task.get('pages', '')[:8]}", *(line for line, _ in results)]) + "\n", encoding="utf-8")
sys.exit(not all(good for _, good in results))
