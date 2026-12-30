"""python run.py --before <Telegram.exe> --next6 <Telegram.exe> --next8 <Telegram.exe> [--sample <folder>] [--jobs 4] [name ...]
python run.py --before9 <Telegram.exe> --next9 <Telegram.exe> --pages-before <repository> --pages-after <repository> [name ...]
python run.py --check [--pages-before <repository> --pages-after <repository>]

Runs the scenes of scenes/*.json without a window, before and after the fixes, and keeps a picture, the tree and the messages of each run.
scene: {"bug": 1, "build": "next6" | "next8" | "next9", "steps": [...], "env": {}, "size": "1000x800", "words": [...], "ids": [...], "see": "...",
        "before": false when the old program lacks the sample data,
        "supply": {"<page .loom from the root of the repository>": {"<state>": value, "replace": {old: new}, "without_host": true, "without_caller": true}}}
The old program is --before9 for next9 and --before for the others. A scene whose program or pages are not given is skipped.
supply: data that only the server has, the same before and after. The pages come from the repositories of --pages-before and --pages-after, which are
the sources of the two programs. They are compiled with loom-screens of the program into a copy of the program of hard links, one for each run,
so the program itself stays as it is. TG_LOOM_SOURCE_ROOT can't do this: it brings a page after the page has opened, too late for its host and states.
A name may be the start of several names. summary.txt has one line per run and says whether the two pictures are the same.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.stdout.reconfigure(errors="replace")
ask = argparse.ArgumentParser()
for name in ("before", "before9", "next6", "next8", "next9"):
    ask.add_argument("--" + name, type=Path)
ask.add_argument("--pages-before", type=Path, help="sources of the old program, for scenes with supply")
ask.add_argument("--pages-after", type=Path, help="sources of the new program, for scenes with supply")
ask.add_argument("--sample", type=Path, help="photos and files for the sample chats")
ask.add_argument("--jobs", type=int, default=4)
ask.add_argument("--out", type=Path, default=HERE / "shots")
ask.add_argument("--check", action="store_true", help="only read the scenes")
ask.add_argument("names", nargs="*")
asked = ask.parse_args()
for name, given in vars(asked).items():
    if isinstance(given, Path):  # the programs run in another folder
        setattr(asked, name, given.resolve())


def loom(value):
    """A Python value as a Loom literal."""
    if value is None or isinstance(value, bool):
        return {None: "nil", True: "true", False: "false"}[value]
    if isinstance(value, dict):
        return "[" + ", ".join(f"{json.dumps(key, ensure_ascii=False)}: {loom(one)}" for key, one in value.items()) + "]" if value else "[:]"
    if isinstance(value, list):
        return "[" + ", ".join(map(loom, value)) + "]"
    return json.dumps(value, ensure_ascii=False)


def set_state(text, name, value):
    """Gives a state another value and no source. The old value may take several lines."""
    found = list(re.finditer(rf"^state {re.escape(name)} = ", text, flags=re.M))
    if len(found) != 1:
        raise ValueError(f"{len(found)} states named {name}")
    end, depth, quoted = found[0].end(), 0, False
    while end < len(text) and (text[end] != "\n" or depth > 0):
        letter = text[end]
        if quoted:
            end += letter == "\\"
            quoted = letter != '"'
        else:
            quoted = letter == '"'
            depth += (letter in "([{") - (letter in ")]}")
        end += 1
    return f"{text[:found[0].end()]}{loom(value)}{text[end:]}"


def supply(place, states):
    """Writes the data of a scene into one page document."""
    text = place.read_text(encoding="utf-8")
    try:
        for old, new in states.get("replace", {}).items():
            if text.count(old) != 1:
                raise ValueError(f"{text.count(old)} times {old!r}")
            text = text.replace(old, new)
        for name, value in states.items():
            if name == "without_host":
                text = re.sub(r"^meta host = .*\n", "", text, flags=re.M) if value else text
            elif name == "without_caller":
                text = re.sub(r"^requires .*\n", "requires account\n", text, flags=re.M) if value else text
            elif name != "replace":
                text = set_state(text, name, value)
    except ValueError as problem:
        raise ValueError(f"{place.name}: {problem}") from None
    place.write_text(text, encoding="utf-8", newline="\n")


def supplied_pages(side, data, work):
    """The page folders of a scene with its data in them: folder in the repository, copy."""
    source = getattr(asked, f"pages_{side}")
    folders = {}
    for file, states in data.items():
        name = Path(file).parent.as_posix()
        if name not in folders:
            folders[name] = work / str(len(folders)) / Path(name).parts[3] / "Loom"
            shutil.copytree(source / name, folders[name])
        supply(folders[name] / Path(file).name, states)
    return folders


def own_program(program, side, data, copy):
    """A copy of the program with the pages of the scene. The files are hard links, only the changed pages are new."""
    folder = program.parent
    work = copy / "work"
    places = {}
    for name, pages in supplied_pages(side, data, work).items():
        target = Path(name).parts[3]
        found = {place.parent.relative_to(folder) for ending in ("bundle", "resources") for place in folder.glob(f"**/*_{target}.{ending}/**/Loom/screens.json")}
        if len(found) != 1:
            raise ValueError(f"the program has {len(found)} folders with the pages of {target}")
        places[found.pop()] = pages
    app = copy / "app"
    for at, folders, files in os.walk(folder):
        here = Path(at).relative_to(folder)
        folders[:] = [one for one in folders if here / one not in places]
        (app / here).mkdir(parents=True, exist_ok=True)
        for one in files:
            try:
                os.link(Path(at) / one, app / here / one)
            except OSError:  # another disk
                shutil.copy2(Path(at) / one, app / here / one)
    tool = next((one for one in sorted(app.glob("loom-screens*")) if one.is_file() and one.suffix in ("", ".exe")), None)
    if tool is None:
        raise ValueError(f"no loom-screens beside {program}")
    libraries = getattr(asked, f"pages_{side}") / "packages/LoomTelegram/Sources/LoomTelegram/Resources/TelegramLibraries.json"
    for place, pages in places.items():
        done = subprocess.run([str(tool), str(pages), str(app / place), str(work / "cache"), str(libraries)], capture_output=True, timeout=600, cwd=app)
        if done.returncode or not (app / place / "screens.json").is_file():
            raise ValueError(f"loom-screens ended with {done.returncode}: " + (done.stdout[-500:] + done.stderr[-2000:]).decode("utf-8", "replace"))
    return app / program.name


scenes = {}
for file in sorted((HERE / "scenes").glob("*.json")):
    for name, scene in json.loads(file.read_text(encoding="utf-8")).items():
        if name in scenes:
            raise SystemExit(f"{name} is there twice")
        if scene["build"] not in ("next6", "next8", "next9") or not all(isinstance(step, str) for step in scene["steps"]) or not scene.get("see"):
            raise SystemExit(f"{file.name}: {name} is not complete")
        scenes[name] = scene
chosen = {name: scene for name, scene in scenes.items() if not asked.names or any(name.startswith(one) for one in asked.names)}
if asked.check:
    problems = []
    for name, scene in chosen.items():
        for side in ("before", "after"):
            if scene.get("supply") and getattr(asked, f"pages_{side}"):
                with tempfile.TemporaryDirectory() as work:
                    try:
                        supplied_pages(side, scene["supply"], Path(work))
                    except (OSError, ValueError) as problem:
                        problems.append(f"{name}, {side}: {problem}")
    print("\n".join([*problems, f"{len(scenes)} scenes, {len(chosen)} chosen"]))
    raise SystemExit(bool(problems))
if not chosen:
    raise SystemExit(f"{len(scenes)} scenes, none chosen")


def program_of(scene, side):
    return getattr(asked, scene["build"] if side == "after" else "before9" if scene["build"] == "next9" else "before")


def lacks(scene):
    """The options without which a scene can't run."""
    missing = []
    for side in ("before", "after") if scene.get("before", True) else ("after",):
        if not program_of(scene, side):
            missing.append("--" + (scene["build"] if side == "after" else "before9" if scene["build"] == "next9" else "before"))
        if scene.get("supply") and not getattr(asked, f"pages_{side}"):
            missing.append(f"--pages-{side}")
    return missing


skipped = {name: missing for name, scene in chosen.items() if (missing := lacks(scene))}
chosen = {name: scene for name, scene in chosen.items() if name not in skipped}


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
    program = program_of(scene, side)
    began = time.time()
    copy = None
    home = Path(tempfile.mkdtemp(prefix="scene-"))
    if asked.sample:
        shutil.copytree(asked.sample, home / "sample")
    else:
        (home / "sample").mkdir()
    (home / "local").mkdir()
    file = asked.out / f"{name}-{side}"
    for old in (".png", ".json", ".log"):
        Path(f"{file}{old}").unlink(missing_ok=True)
    if scene.get("supply"):
        copy = Path(tempfile.mkdtemp(prefix="p-", dir=asked.out))
        try:
            program = own_program(program, side, scene["supply"], copy)
        except (OSError, ValueError, subprocess.SubprocessError) as problem:
            shutil.rmtree(copy, ignore_errors=True)
            shutil.rmtree(home, ignore_errors=True)
            Path(f"{file}.log").write_text(str(problem), encoding="utf-8")
            return name, side, None, f"  {side}: NOT RUN, " + " / ".join(str(problem).splitlines())[:600], False
    environment = dict(os.environ, TG_LOOM_SOURCE_ROOT="", TG_CHECK_6="1", TG_OFFLINE_SEED_MESSAGES="1", LOCALAPPDATA=str(home / "local")) | scene.get("env", {})
    command = [program, "--root", home / "root", "--sample", home / "sample", "--day", "--size", scene.get("size", "1000x800"),
               *scene["steps"], "--wait", "1", "--wait", "1", "--shot", f"{file}.png", "--tree", f"{file}.json"]
    try:
        done = subprocess.run([str(part) for part in command], capture_output=True, timeout=180, env=environment, cwd=home)
        status, messages = done.returncode, done.stdout + done.stderr
    except subprocess.TimeoutExpired as late:
        status, messages = "timeout", (late.stdout or b"") + (late.stderr or b"")
    except OSError as problem:
        status, messages = "none", str(problem).encode()
    messages = messages.decode("utf-8", "replace")
    Path(f"{file}.log").write_text(messages, encoding="utf-8")
    shutil.rmtree(home, ignore_errors=True)
    if copy:
        shutil.rmtree(copy, ignore_errors=True)
    good = status == 0
    try:
        seen = walk(json.loads(Path(f"{file}.json").read_text(encoding="utf-8")), {"texts": [], "ids": []})
        marks = [f"{'shows' if any(word in text for text in seen['texts']) else 'LACKS'} {word!r}" for word in scene.get("words", ())]
        marks += [f"{'has' if one in seen['ids'] else 'NO'} #{one}" for one in scene.get("ids", ())]
    except (OSError, ValueError):
        marks, good = ["no tree"], False
    picture = Path(f"{file}.png")
    mark = hashlib.sha256(picture.read_bytes()).hexdigest() if picture.is_file() else None
    last = "" if status == 0 else " | " + " / ".join(messages.strip().splitlines()[-2:])[:400]
    return name, side, mark, f"  {side}: exit {status}, {time.time() - began:.0f} s; " + "; ".join(marks) + last, good and mark is not None


asked.out.mkdir(parents=True, exist_ok=True)
started = time.time()
jobs = [(name, side) for name, scene in chosen.items() for side in ("before", "after") if side == "after" or scene.get("before", True)]
with ThreadPoolExecutor(asked.jobs) as pool:
    results = list(pool.map(run, jobs))
lines, wrong, alike = [], 0, 0
for name, scene in chosen.items():
    mine = [one for one in results if one[0] == name]
    marks = [mark for _, _, mark, _, _ in mine]
    same = len(marks) == 2 and marks[0] is not None and marks[0] == marks[1]
    alike += same
    wrong += not all(good for *_, good in mine)
    lines += [f"{name} (bug {scene['bug']}):{' THE SAME PICTURE' if same else ''} {scene['see']}", *(line for *_, line, _ in mine)]
lines += [f"{name}: SKIPPED, no {' '.join(missing)}" for name, missing in skipped.items()]
lines.append(f"Total: {len(chosen)} scenes, {wrong} with an error, {alike} with the same pictures, {len(skipped)} skipped, {(time.time() - started) / 60:.1f} min")
(asked.out / "summary.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
print("\n".join(lines))
