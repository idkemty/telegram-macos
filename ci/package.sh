#!/bin/bash
# package.sh <commit> <package>: the Rust library of the app and the tests of packages/<package> on the Mac, one class after the other.
set -uo pipefail
sha=$1 package=$2 work="$RUNNER_TEMP/t" out="$RUNNER_TEMP/out"
mkdir -p "$out"
[ -d /Applications/Xcode_26.2.app ] && sudo xcode-select --switch /Applications/Xcode_26.2.app
sw_vers; uname -m; swift --version 2>&1 | head -2
git init -q "$work" && cd "$work" || exit 1
git fetch -q --depth 1 "https://github.com/$GITHUB_REPOSITORY" "$sha" || git fetch -q --depth 1 https://github.com/TelegramMessenger/telegram-macos "$sha" || exit 1
git checkout -q FETCH_HEAD && git log -1 --format='== %H %s'
git remote add origin https://github.com/TelegramMessenger/telegram-macos
git config --global url.https://github.com/.insteadOf git@github.com:
git submodule update -q --init --depth 1 -- packages/Loom || exit 1
(cd rust && rustup show active-toolchain || rustup toolchain install) 2>&1 | tail -1
{ (cd rust/app && cargo fetch --locked) && bash rust/app/build.sh; } > "$out/rust.log" 2>&1 || { tail -40 "$out/rust.log" | cut -c1-400; exit 1; }
echo "Rust part of the app ready after $SECONDS s"
all=(--package-path "packages/$package" --scratch-path "$RUNNER_TEMP/p")
for try in 1 2; do
    swift build --build-tests "${all[@]}" > "$out/build-$try.log" 2>&1; result=$?
    echo "Try $try ended with $result after $SECONDS s"
    [ $result = 0 ] && break
    grep -aE 'error: |fatal|[Uu]ndefined' "$out/build-$try.log" | sort -u | cut -c1-400 | head -30
done
[ $result = 0 ] || exit 1
classes="$(swift test list --skip-build "${all[@]}" 2> "$out/list.log" | grep -oE '^[A-Za-z0-9_]+\.[A-Za-z0-9_]+' | sort -u)"
[ -n "$classes" ] || { tail -20 "$out/list.log"; exit 1; }
bad=0
for class in $classes; do
    swift test --skip-build "${all[@]}" --filter "$class/" > "$out/$class.log" 2>&1; result=$?
    echo "$class: exit $result; $(grep -aoE 'Executed [1-9][0-9]* tests?, with.*failures?' "$out/$class.log" | sort -u | tr '\n' ';')"
    [ $result = 0 ] || { bad=1; grep -aE 'error: |[Ff]atal|crash' "$out/$class.log" | cut -c1-400 | head -20 | sed 's/^/    /'; }
done
exit $bad
