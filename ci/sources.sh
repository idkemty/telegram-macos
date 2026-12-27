#!/bin/bash
# sources.sh <commit> <folder> [patch ...]: the commit in <folder>/t with its submodules, over HTTPS, as in packages/TelegramHost/README.md,
# and these files of ci/patches laid over it, "loom-..." over packages/Loom.
set -euo pipefail
sha=$1 root=$2; shift 2
patches="$PWD/ci/patches"
mkdir -p "$root/t" && cd "$root/t"
again() { for try in 1 2 3 4; do "$@" && return; sleep $((try * 10)); done; return 1; }

git init -q .
again git fetch -q --depth 1 "https://github.com/$GITHUB_REPOSITORY" "$sha" || again git fetch -q --depth 1 https://github.com/TelegramMessenger/telegram-macos "$sha"
git checkout -q FETCH_HEAD
git log -1 --format='Building %H: %s'
git remote add origin https://github.com/TelegramMessenger/telegram-macos
again git submodule update -q --init --depth 1 -- packages/Loom third-party/widget-sandbox third-party/twidget submodules/tlottie submodules/tg_owt submodules/tgcalls submodules/libprisma submodules/tinyasr
rm -rf submodules/telegram-ios
again git clone -q --filter=blob:none --single-branch --branch loom-macos-pin https://github.com/TelegramMessenger/Telegram-iOS.git submodules/telegram-ios
again git -C submodules/telegram-ios submodule update -q --init --depth 1 -- third-party/mtproto-engine third-party/td/td
git -C submodules/telegram-ios log -1 --format='telegram-ios %H'
for file in "$@"; do
    place=.; [[ $file == loom-* ]] && place=packages/Loom
    git -C "$place" apply "$patches/$file"
    echo "$file over $place at $(git -C "$place" rev-parse HEAD):"; git -C "$place" diff --stat --ignore-submodules=all
done
# The same times in every run, so that a build that ran out of time can go on in the next one.
aged() { find "$1" -name .git -prune -o -type f -exec touch -h -d "@$(git -C "$2" log -1 --format=%ct)" {} +; }
aged . .
aged submodules/telegram-ios submodules/telegram-ios
df -h "$root/"
