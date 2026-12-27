"""fields.py <folder> <pictures> <name> ...: the text fields of up to three apps (app-first, app-second, app-third) in real windows on a virtual screen
of Linux, in the made-up account, by day and by night: empty, with text, with everything selected, and without the keyboard, which goes to
another field of the app or to another window. Each picture is compared between the apps, and its colours are counted.
"""
import json
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

root, out = Path(sys.argv[1]), Path(sys.argv[2]).resolve()
here = Path(__file__).resolve().parent
sides = dict(zip(sys.argv[3:], (root / f"app-{place}" for place in ("first", "second", "third"))))
out.mkdir(parents=True, exist_ok=True)
TEXT = "Hello from the lab, a message with a sampel"
SCENES = json.loads((here / "fields.json").read_text(encoding="utf-8"))
lines = []


def say(text):
    print(text, flush=True)
    lines.append(text)
    (out / "fields.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")


def ask(*command):
    done = subprocess.run([str(part) for part in command], capture_output=True, text=True, errors="replace")
    return done.stdout.strip()


def digest(file):
    return hashlib.sha256(Path(file).read_bytes()).hexdigest()


def windows():
    found = ask("xdotool", "search", "--onlyvisible", "--name", ".*").split()
    return [one for one in found if ask("xdotool", "getwindowpid", one)]


def crop(name, area):
    x, y, width, height = area
    return ["convert", out / f"{name}.png", "-crop", f"{width}x{height}+{x}+{y}", "+repage", "-depth", "8"]


def pixels(name, area):
    data = subprocess.run([*map(str, crop(name, area)), "rgb:-"], capture_output=True).stdout
    return [data[at:at + 3] for at in range(0, len(data), 3)]


def colours(name, area, count=6):
    found = {}
    for one in pixels(name, area):
        found[one] = found.get(one, 0) + 1
    return ", ".join(f"#{one.hex()} {number}" for one, number in sorted(found.items(), key=lambda item: -item[1])[:count])


def differ(one, two, area):
    if not all((out / f"{name}.png").is_file() for name in (one, two)):
        return "not compared"
    pairs = list(zip(pixels(one, area), pixels(two, area)))
    unlike = [(a, b) for a, b in pairs if a != b]
    changes = {}
    for pair in unlike:
        changes[pair] = changes.get(pair, 0) + 1
    most = ", ".join(f"#{a.hex()} to #{b.hex()} {number}" for (a, b), number in sorted(changes.items(), key=lambda item: -item[1])[:3])
    return f"{len(unlike)} different pixels" + (f" ({most})" if most else "")


def picture(name, window, blinks=None):
    """With a blinking caret the picture is one that has it: the one of six with the most pixels unlike the most usual colour near the text."""
    shots = []
    for number in range(6 if blinks else 1):
        file = out / f"{name}{f'-{number}' if blinks else ''}.png"
        ask("import", "-window", window, file)
        shots.append(file)
        if blinks:
            time.sleep(0.2)
    if blinks:
        def ink(file):
            data = pixels(file.stem, blinks)
            usual = max(set(data), key=data.count)
            return sum(one != usual for one in data)
        best = max(shots, key=ink)
        shutil.copyfile(best, out / f"{name}.png")
        for file in shots:
            file.unlink()


def run(scene, side, theme):
    what = SCENES[scene]
    folder, name = sides[side], f"{scene}-{theme}-{side}"
    home = Path(tempfile.mkdtemp())
    media = home / "sample"
    media.mkdir()
    for file in ("photo.jpg", "photo.png"):
        ask("convert", "-size", "640x960", "gradient:#406080-#203040", media / file)
    environment = dict(os.environ, TG_LOOM_SOURCE_ROOT="", HOME=str(home), XDG_CONFIG_HOME=str(home / "config"), XDG_DATA_HOME=str(home / "data"),
                       XDG_CACHE_HOME=str(home / "cache"), LD_LIBRARY_PATH=str(folder), **what.get("environment", {}))
    look = [] if theme == "system" else [f"--{theme}"]
    command = [folder / "Telegram", "--root", home / "root", "--sample", media, *look, "--size", "1000x800", *what["open"]]
    if what.get("trees"):
        # Where things are: the same page without a window.
        subprocess.run([str(part) for part in [*command, "--wait", "9", "--shot", out / f"{name}-tree.png", "--tree", out / f"{name}-tree.json"]], capture_output=True, env=environment, cwd=home, timeout=200)
    system = what.get("system", {}).get(theme)
    if system:
        command = ["dbus-run-session", "--", "/usr/bin/python3", here / "portal.py", system, *command]
    log = (out / f"{name}.log").open("wb")
    program = subprocess.Popen([str(part) for part in command], stdout=log, stderr=log, env=environment, cwd=home)
    other = None
    try:
        for _ in range(120):
            time.sleep(1)
            if windows() or program.poll() is not None:
                break
        time.sleep(what.get("settle", 12))
        first = windows()
        if len(first) != 1:
            say(f"{name}: windows {first}, exit {program.poll()}")
            return
        main = first[0]
        running = ask("pgrep", "-x", "Telegram").split()
        ask("xdotool", "windowmove", main, 0, 0)
        ask("xdotool", "windowfocus", "--sync", main)
        time.sleep(1)
        picture(f"{name}-0-start", main)
        say(f"{name}: runs " + "; ".join(f"{ask('readlink', f'/proc/{one}/exe')} {digest(f'/proc/{one}/exe')}" for one in running))

        def click(place, wait=1.5):
            ask("xdotool", "mousemove", "--window", main, *place)
            time.sleep(0.4)
            ask("xdotool", "click", 1)
            time.sleep(wait)

        def rest():
            ask("xdotool", "mousemove", "--window", main, *what.get("rest", (640, 400)))
            time.sleep(1)

        area = what["area"]
        click(what["field"])
        rest()
        picture(f"{name}-1-empty", main, blinks=area)
        ask("xdotool", "type", "--delay", "60", TEXT)
        time.sleep(2)
        picture(f"{name}-2-typed", main, blinks=area)
        ask("xdotool", "key", "ctrl+a")
        time.sleep(1.5)
        picture(f"{name}-3-selected", main)
        if what.get("flip"):
            # The desktop changes its appearance while the text is selected, and portal.py tells the app.
            (home / "flip").touch()
            time.sleep(5)
            picture(f"{name}-3-switched", main)
        other = subprocess.Popen(["xev", "-geometry", "200x100+1300+100"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(2)
        ask("xdotool", "search", "--name", "Event Tester", "windowfocus", "--sync")
        time.sleep(1.5)
        picture(f"{name}-4-other-window", main)
        other.terminate()
        time.sleep(1)
        ask("xdotool", "windowfocus", "--sync", main)
        time.sleep(1)
        if what.get("elsewhere"):
            if isinstance(what["elsewhere"], str):
                ask("xdotool", "key", what["elsewhere"])
                time.sleep(1.5)
            else:
                # A story goes on soon after its field has lost the keyboard.
                click(what["elsewhere"], what.get("quick", 1.5))
            if not what.get("quick"):
                rest()
            picture(f"{name}-5-other-field", main)
    finally:
        if other and other.poll() is None:
            other.terminate()
        subprocess.run(["pkill", "-x", "Telegram"])
        try:
            program.wait(20)
        except subprocess.TimeoutExpired:
            program.kill()
        log.close()
        file = out / f"{name}.log"
        file.write_text(file.read_text(encoding="utf-8", errors="replace").replace(str(home), "<home>"), encoding="utf-8")
        shutil.rmtree(home, ignore_errors=True)


os.environ["DISPLAY"] = ":77"
screen = subprocess.Popen(["Xvfb", ":77", "-screen", "0", "1700x900x24", "-nolisten", "tcp"])
time.sleep(2)
manager = subprocess.Popen(["openbox"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(1)
say(ask("lsb_release", "-ds") + ", " + ask("uname", "-r"))
names = list(sides)
for side, folder in sides.items():
    say(f"{side}: Telegram {digest(folder / 'Telegram')}, {(folder / 'Telegram').stat().st_size} bytes")
    if side != names[0]:
        say(f"{side}: files unlike those of {names[0]}: " + "; ".join(line.replace(str(root), "") for line in ask("diff", "-rq", sides[names[0]], folder).splitlines()))
STATES = ("1-empty", "2-typed", "3-selected", "3-switched", "4-other-window", "5-other-field")
for scene, what in SCENES.items():
    for theme in what["themes"]:
        for side in names:
            run(scene, side, theme)
        for state in STATES:
            if not (out / f"{scene}-{theme}-{names[0]}-{state}.png").is_file():
                continue
            say(f"== {scene}, {theme}, {state}")
            for side in names:
                if (out / f"{scene}-{theme}-{side}-{state}.png").is_file():
                    say(f"   {side}: {colours(f'{scene}-{theme}-{side}-{state}', what['area'])}")
            for one, two in zip(names, names[1:]):
                pair = [f"{scene}-{theme}-{side}-{state}" for side in (one, two)]
                say(f"   {one} to {two}: field {differ(*pair, what['area'])}; whole window {differ(*pair, (0, 0, 1000, 800))}")
# Cut out for a description: the field with a little of what is around it.
(out / "crops").mkdir(exist_ok=True)
for scene, area in (("chat", (302, 690, 698, 110)), ("contact", (350, 210, 300, 380)), ("switch", (302, 690, 698, 110))):
    for file in sorted(out.glob(f"{scene}-*-[1-5]-*.png")):
        subprocess.run([*map(str, crop(file.stem, area)), str(out / "crops" / file.name)])
manager.terminate()
screen.terminate()
