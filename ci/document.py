"""document.py <folder> <pictures>: opens ci/document.md in the old and in the new app, in real windows on a virtual screen of Linux.

--shot draws only the first window, and an article opens in a second one. The made-up account has one document, "Quarterly Report.pdf", whose bytes come
from the folder of --sample. Its name in the program is replaced by one of the same length that ends in .md, the same in both apps: 20 bytes of Telegram,
no helper is touched. A click on it opens the article, which DocumentFastService prepares.
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

root, out = Path(sys.argv[1]), Path(sys.argv[2]).resolve()
here = Path(__file__).resolve().parent
out.mkdir(parents=True, exist_ok=True)
OLD, NEW = b"Quarterly Report.pdf", b"Quarterly Reports.md"
HELPER = "DocumentFastService"
GONE = [b"DocumentHTMLCodeUnit", b"replacingFormulas", b"rawTags", b"tagEnds"]
SIZE, PAGE = (1000, 800), (760, 2300)
lines = []


def say(text):
    print(text, flush=True)
    lines.append(text)
    (out / "document.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")


def ask(*command, check=False):
    done = subprocess.run([str(part) for part in command], capture_output=True, text=True, errors="replace")
    if check and done.returncode:
        raise SystemExit(f"{command} ended with {done.returncode}: {done.stderr}")
    return done.stdout.strip()


def digest(file):
    return hashlib.sha256(Path(file).read_bytes()).hexdigest()


def prepare(side):
    folder = root / ("app-before" if side == "before" or not (root / "app").is_dir() else "app")
    program = folder / "Telegram"
    data = program.read_bytes()
    if NEW not in data:
        if data.count(OLD) != 1:
            raise SystemExit(f"{program} has {data.count(OLD)} times {OLD}")
        say(f"{side}: Telegram {hashlib.sha256(data).hexdigest()}, then the name of the document changed at {data.index(OLD)}")
        program.write_bytes(data.replace(OLD, NEW))
    helper = folder / HELPER
    content = helper.read_bytes()
    say(f"{side}: {HELPER} {digest(helper)}, {len(content)} bytes; names in it: " + ", ".join(f"{name.decode()} {content.count(name)}" for name in GONE))
    return folder


def windows():
    found = ask("xdotool", "search", "--onlyvisible", "--name", ".*").split()
    return {one: ask("xdotool", "getwindowname", one) for one in found if ask("xdotool", "getwindowpid", one)}


def picture(name, window="root"):
    ask("import", "-window", window, out / f"{name}.png")


def place(node, found):
    """The frames of the elements whose text is the new name."""
    if isinstance(node, dict):
        if isinstance(node.get("text"), str) and NEW.decode() in node["text"]:
            found.append(node.get("frame"))
        for value in node.values():
            place(value, found)
    elif isinstance(node, list):
        for value in node:
            place(value, found)
    return found


def center(frame):
    if isinstance(frame, dict):
        frame = [frame[key] for key in ("x", "y", "width" if "width" in frame else "w", "height" if "height" in frame else "h")]
    return round(frame[0] + frame[2] / 2), round(frame[1] + frame[3] / 2)


def run(name, side, theme):
    folder = folders[side]
    home = Path(tempfile.mkdtemp())
    media = home / "sample"
    media.mkdir()
    shutil.copyfile(here / "document.md", media / "document.pdf")
    environment = dict(os.environ, TG_LOOM_SOURCE_ROOT="", HOME=str(home), XDG_CONFIG_HOME=str(home / "config"), XDG_DATA_HOME=str(home / "data"),
                       XDG_CACHE_HOME=str(home / "cache"), LD_LIBRARY_PATH=str(folder))
    common = ["--sample", media, f"--{theme}", "--size", "x".join(map(str, SIZE)), "--open", "chat.screen", "--peer", "7770002"]
    if "at" not in spot:
        tree = out / "chat.json"
        done = subprocess.run([str(part) for part in (folder / "Telegram", "--root", home / "first", *common, "--wait", "12", "--wait", "1", "--shot", out / "chat.png", "--tree", tree)],
                              capture_output=True, timeout=300, env=environment, cwd=home)
        frames = place(json.loads(tree.read_text(encoding="utf-8")), []) if tree.is_file() else []
        say(f"The chat drawn without a window: exit {done.returncode}, the document at {frames}")
        if not frames:
            say(done.stderr.decode("utf-8", "replace")[-3000:])
            return
        spot["at"] = center(frames[-1])
    helpers = {}
    ended = threading.Event()

    def follow():
        while not ended.wait(0.02):
            for one in ask("pgrep", "-x", HELPER[:15]).split():
                if one not in helpers:
                    program = ask("sudo", "readlink", f"/proc/{one}/exe")
                    if program:
                        helpers[one] = f"{program} {ask('sudo', 'sha256sum', f'/proc/{one}/exe').split(' ')[0]}"

    watcher = threading.Thread(target=follow)
    watcher.start()
    log = (out / f"{name}.log").open("wb")
    program = subprocess.Popen([str(part) for part in (folder / "Telegram", "--root", home / "root", *common)], stdout=log, stderr=log, env=environment, cwd=home)
    try:
        for _ in range(120):
            time.sleep(1)
            if windows() or program.poll() is not None:
                break
        time.sleep(15)
        first = windows()
        if len(first) != 1:
            say(f"{name}: windows {first}, exit {program.poll()}")
            picture(f"{name}-screen")
            return
        main = next(iter(first))
        ask("xdotool", "windowmove", main, 0, 0)
        time.sleep(2)
        picture(f"{name}-chat")
        ask("xdotool", "mousemove", "--window", main, *spot["at"])
        time.sleep(0.5)
        ask("xdotool", "click", 1)
        second = {}
        for _ in range(60):
            time.sleep(0.5)
            second = {one: title for one, title in windows().items() if one != main}
            if second:
                break
        time.sleep(4)
        picture(f"{name}-screen")
        say(f"{name}: clicked at {spot['at']}, second window {second}, helpers " + ("; ".join(helpers.values()) or "none"))
        if not second:
            return
        page = next(iter(second))
        picture(f"{name}-opened", page)
        ask("xdotool", "windowsize", page, *PAGE)
        ask("xdotool", "windowmove", page, 0, 0)
        ask("xdotool", "mousemove", 1650, 2350)
        time.sleep(6)
        picture(name, page)
        time.sleep(2)
        picture(f"{name}-later", page)
        say(f"{name}: the page is {ask('identify', '-format', '%wx%h, %k colors', out / f'{name}.png')}; 2 seconds later {differ(name, f'{name}-later')}")
    finally:
        ended.set()
        watcher.join()
        program.terminate()
        try:
            program.wait(20)
        except subprocess.TimeoutExpired:
            program.kill()
        log.close()
        file = out / f"{name}.log"
        file.write_text(file.read_text(encoding="utf-8", errors="replace").replace(str(home), "<home>"), encoding="utf-8")
        shutil.rmtree(home, ignore_errors=True)


def differ(one, two):
    files = [out / f"{name}.png" for name in (one, two)]
    if not all(file.is_file() for file in files):
        return "not compared"
    done = subprocess.run(["compare", "-metric", "AE", *map(str, files), str(out / f"diff-{one}-{two}.png")], capture_output=True, text=True)
    return f"{done.stderr.strip()} different pixels"


spot = {}
screen = subprocess.Popen(["Xvfb", ":77", "-screen", "0", "1700x2400x24", "-nolisten", "tcp"])
os.environ["DISPLAY"] = ":77"
time.sleep(2)
manager = subprocess.Popen(["openbox"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(1)
say(ask("lsb_release", "-ds") + ", " + ask("uname", "-r"))
folders = {side: prepare(side) for side in ("before", "after")}
RUNS = [("before", "before", "day"), ("after", "after", "day"), ("before-again", "before", "day"), ("before-night", "before", "night"), ("after-night", "after", "night")]
for one in RUNS:
    run(*one)
for pair in (("before", "after"), ("before", "before-again"), ("before-night", "after-night")):
    say(f"{pair[0]} and {pair[1]}: {differ(*pair)}")
manager.terminate()
screen.terminate()
sys.exit(not all((out / f"{name}.png").is_file() for name, _, _ in RUNS))
