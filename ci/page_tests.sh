#!/bin/bash
# page_tests.sh <folder> <package> <commit>...: the tests <page>.test.loom of the package at each commit, with the LoomDesktop of
# packages/Loom that lies in <folder>/desk or is built there first. <folder>/t is a checkout of the first commit.
set -uo pipefail
root=$1 package=$2; shift 2
cd "$root/t"
loom="$(git -C packages/Loom rev-parse HEAD)"
if [ ! -e "$root/desk/loom" ]; then
    (cd packages/Loom/Devkit/desktop && LOOM_HOST_AVX2=0 CARGO_PROFILE_RELEASE_LTO=false bash ./package.sh) > "$root/desk.log" 2>&1 || { tail -40 "$root/desk.log" | cut -c1-400; exit 1; }
    mkdir -p "$root/desk" && cp -R packages/Loom/Devkit/desktop/dist/LoomDesktop/. "$root/desk/" && echo "$loom" > "$root/desk/loom"
fi
echo "LoomDesktop of $loom ready after $SECONDS s"

pages="packages/$package/Sources/$package/Loom" bad=0
for sha in "$@"; do
    git cat-file -e "$sha^{commit}" 2>/dev/null || git fetch -q --depth 1 "https://github.com/$GITHUB_REPOSITORY" "$sha" || git fetch -q --depth 1 origin "$sha" || exit 1
    git checkout -q -f "$sha" || exit 1
    [ "$(git rev-parse "$sha:packages/Loom")" = "$loom" ] || { echo "$sha needs another Loom"; exit 1; }
    log="$root/pages-${sha:0:8}.log"
    "$root/desk/LoomDesktop" --test "$pages" --prelude packages/LoomTelegram/Sources/LoomTelegram/Resources/prelude.loom --strings Telegram-Mac/en.lproj/Localizable.strings > "$log" 2>&1; result=$?
    echo "== $package at ${sha:0:8}: exit $result after $SECONDS s, $(find "$pages" -name '*.test.loom' | wc -l) files, $(cat $(find "$pages" -name '*.test.loom') | grep -c '^test ') tests in them"
    cut -c1-600 "$log" | tail -60
    [ $result = 0 ] || bad=1
done
exit $bad
