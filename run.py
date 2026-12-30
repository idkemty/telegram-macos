"""python run.py --before <Telegram.exe> --next6 <Telegram.exe> --next8 <Telegram.exe> [--sample <folder>] [--jobs 4] [name ...]

Runs the scenes of scenes/*.json without a window, before and after the fixes, and keeps a picture, the tree and the messages of each run.
scene: {"bug": 1, "build": "next6" | "next8", "steps": [...], "env": {}, "size": "1000x800", "words": [...], "ids": [...], "see": "...",
        "before": false when the old program lacks the sample data}
A name may be the start of several names. summary.txt has one line per run and says whether the two pictures are the same.
"""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
ask = argparse.ArgumentParser()
for name in ("before", "next6", "next8"):
    ask.add_argument("--" + name, type=Path)
ask.add_argument("--sample", type=Path, help="photos and files for the sample chats")
ask.add_argument("--jobs", type=int, default=4)
ask.add_argument("--out", type=Path, default=HERE / "shots")
ask.add_argument("--check", action="store_true", help="only read the scenes")
ask.add_argument("names", nargs="*")
asked = ask.parse_args()

scenes = {}
for file in sorted((HERE / "scenes").glob("*.json")):
    for name, scene in json.loads(file.read_text(encoding="utf-8")).items():
        if name in scenes:
            raise SystemExit(f"{name} is there twice")
        if scene["build"] not in ("next6", "next8") or not all(isinstance(step, str) for step in scene["steps"]) or not scene.get("see"):
            raise SystemExit(f"{file.name}: {name} is not complete")
        scenes[name] = scene
chosen = {name: scene for name, scene in scenes.items() if not asked.names or any(name.startswith(one) for one in asked.names)}
if asked.check or not chosen:
    raise SystemExit(f"{len(scenes)} scenes, {len(chosen)} chosen")


def walk(node, seen):
    if isinstance(node, dict):
        if node.get("visible", True) is not False:
            if isinstance(node.get("text"), str) and node["text"].strip():
                seen["texts"].append(node["text"].strip())
            if node.get("id"):
                seen["ids"].append(str(node["id"]))
        for value in node.values():
            walk(value, seen)
    elif isinstance(node, list):
        for value in node:
            walk(value, seen)
    return seen


def run(job):
    name, side = job
    scene = chosen[name]
    program = asked.before if side == "before" else getattr(asked, scene["build"])
    home = Path(tempfile.mkdtemp(prefix="scene-"))
    if asked.sample:
        shutil.copytree(asked.sample, home / "sample")
    else:
        (home / "sample").mkdir()
    (home / "local").mkdir()
    file = asked.out / f"{name}-{side}"
    environment = dict(os.environ, TG_LOOM_SOURCE_ROOT="", TG_CHECK_6="1", TG_OFFLINE_SEED_MESSAGES="1", LOCALAPPDATA=str(home / "local")) | scene.get("env", {})
    command = [program, "--root", home / "root", "--sample", home / "sample", "--day", "--size", scene.get("size", "1000x800"),
               *scene["steps"], "--wait", "1", "--wait", "1", "--shot", f"{file}.png", "--tree", f"{file}.json"]
    began = time.time()
    try:
        done = subprocess.run([str(part) for part in command], capture_output=True, timeout=180, env=environment, cwd=home)
        status, messages = done.returncode, done.stdout + done.stderr
    except subprocess.TimeoutExpired as late:
        status, messages = "timeout", (late.stdout or b"") + (late.stderr or b"")
    messages = messages.decode("utf-8", "replace")
    Path(f"{file}.log").write_text(messages, encoding="utf-8")
    shutil.rmtree(home, ignore_errors=True)
    try:
        seen = walk(json.loads(Path(f"{file}.json").read_text(encoding="utf-8")), {"texts": [], "ids": []})
        marks = [f"{'shows' if any(word in text for text in seen['texts']) else 'LACKS'} {word!r}" for word in scene.get("words", ())]
        marks += [f"{'has' if one in seen['ids'] else 'NO'} #{one}" for one in scene.get("ids", ())]
    except (OSError, ValueError):
        marks = ["no tree"]
    picture = Path(f"{file}.png")
    mark = hashlib.sha256(picture.read_bytes()).hexdigest() if picture.is_file() else None
    last = "" if status == 0 else " | " + " / ".join(messages.strip().splitlines()[-2:])[:400]
    return name, side, mark, f"  {side}: exit {status}, {time.time() - began:.0f} s; " + "; ".join(marks) + last


asked.out.mkdir(parents=True, exist_ok=True)
jobs = [(name, side) for name, scene in chosen.items() for side in ("before", "after") if side == "after" or scene.get("before", True)]
with ThreadPoolExecutor(asked.jobs) as pool:
    results = list(pool.map(run, jobs))
lines = []
for name, scene in chosen.items():
    mine = [one for one in results if one[0] == name]
    marks = [mark for _, _, mark, _ in mine]
    same = " THE SAME PICTURE" if len(marks) == 2 and marks[0] and marks[0] == marks[1] else ""
    lines += [f"{name} (bug {scene['bug']}):{same} {scene['see']}", *(line for *_, line in mine)]
(asked.out / "summary.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
print("\n".join(lines))
