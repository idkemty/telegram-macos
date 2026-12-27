#!/bin/bash
# helper.sh <folder> <package> <helper> <before> <after>: after build.sh, builds one helper of the same checkout again, by the function of build.py
# and in its folder, first as it is and then with the change between two commits, and leaves the second one in <folder>/app/changed.
set -euo pipefail
root=$1 package=$2 name=$3 before=$4 after=$5; cd "$root/t"
build() {
    PYTHONPATH=packages/TelegramHost python3 -B - "$root/b/$1/$name" "$package" "$name" > "$root/helper-$1.log" 2>&1 <<'P' || { tail -40 "$root/helper-$1.log" | cut -c1-400; exit 1; }
import os, sys
from pathlib import Path
import build
os.environ["CLIENT_CALLS_LIBRARY"] = (build.CALL_ENGINE / build.architecture() / "lib").as_posix()
build.build_helper(sys.argv[2], sys.argv[3], Path(sys.argv[1]), build.default_jobs())
P
    sum="$(sha256sum < "$root/b/$1/$name/$name")"; echo "$1: $sum"
}
own="$(sha256sum < "$root/app/$name")"; echo "in the app: $own"
echo "Files unlike those of the commit after the build of the app: $(git status --porcelain --untracked-files=no --ignore-submodules=all | tr '\n' ';')"
build helpers-same
[ "$sum" = "$own" ] || { echo "Built again without the change, it isn't the one of the app"; exit 1; }
for sha in "$before" "$after"; do
    git fetch -q --depth 1 "https://github.com/$GITHUB_REPOSITORY" "$sha" || git fetch -q --depth 1 https://github.com/TelegramMessenger/telegram-macos "$sha"
done
git diff --binary "$before" "$after" | git apply
echo "Changed in $(git rev-parse HEAD), as from $before to $after:"
git diff --stat --ignore-submodules=all
build helpers-changed
[ "$sum" != "$own" ] || { echo "The change makes no difference to the helper"; exit 1; }
mkdir -p "$root/app/changed"
cp "$root/b/helpers-changed/$name/$name" "$root/app/changed/"
echo "$package/$name of $(git rev-parse HEAD) with the change from $before to $after" > "$root/app/changed/change.txt"
