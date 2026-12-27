"""pages.py <folder>: the page documents before and after the change, in <folder>/before and <folder>/after.

look.py compiles the folders named in <folder>/changed.txt and puts them into the app, so a branch that changes only documents needs no build of its own.
"""
import json
import subprocess
import sys
from pathlib import Path

root = Path(sys.argv[1] + "/")
task = json.loads(Path("ci/task.json").read_text(encoding="utf-8"))
UPSTREAM, FORK = "https://github.com/TelegramMessenger/telegram-macos", "https://github.com/idkemty/telegram-macos"
PLACES = ["/packages/", "/Telegram-Mac/en.lproj/", "/skins/", "/Resources/tgs/"]


def git(folder, *arguments, text=None):
    return subprocess.run(["git", "-C", str(folder), *arguments], check=True, input=text, stdout=subprocess.PIPE).stdout


def fetch(folder, sha):
    for remote in ("fork", "upstream"):
        if subprocess.run(["git", "-C", str(folder), "fetch", "-q", "--depth", "1", "--filter=blob:none", remote, sha]).returncode == 0:
            return
    sys.exit(f"{sha} can't be fetched")


def checkout(name, sha):
    folder = root / name
    folder.mkdir(parents=True)
    git(folder, "init", "-q")
    for remote, address in (("fork", FORK), ("upstream", UPSTREAM)):
        git(folder, "remote", "add", remote, address)
        git(folder, "config", f"remote.{remote}.promisor", "true")
    git(folder, "sparse-checkout", "set", "--no-cone", *PLACES)
    fetch(folder, sha)
    git(folder, "checkout", "-q", sha)
    return folder


before = checkout("before", task["app"])
changed = set()
after = checkout("after", task.get("after_app") or task["app"])
if task.get("pages"):
    fetch(after, task["pages"])
    fetch(after, task["pages_base"])
    change = git(after, "diff", "--binary", task["pages_base"], task["pages"])
    git(after, "apply", "--3way", "-", text=change)
    print(git(after, "diff", "--stat", "HEAD").decode())
    names = git(after, "diff", "--name-only", "HEAD").decode().split()
    changed = {name.split("/Loom/")[0] + "/Loom" for name in names if "/Loom/" in name}
    if other := [name for name in names if "/Loom/" not in name]:
        print("Not a page document, so it needs after_app to have an effect:", *other)
(root / "changed.txt").write_text("\n".join(sorted(changed)) + "\n", encoding="utf-8")
