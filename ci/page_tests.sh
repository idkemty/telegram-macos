#!/bin/bash
# page_tests.sh <folder> <package>[/<page>] <commit>...: the tests <page>.test.loom of the package at each commit, with the LoomDesktop of
# packages/Loom that lies in <folder>/desk or is built there first. <folder>/t is a checkout of the first commit.
set -uo pipefail
root=$1 package=$2; shift 2
cd "$root/t"
loom="$(git -C packages/Loom rev-parse HEAD)"
if [ ! -e "$root/desk/loom" ]; then
    # LoomDesktop is linked with the Rust part of the app, as in tests.sh.
    if [ -f rust/app/build.sh ]; then
        (cd rust && rustup show active-toolchain || rustup toolchain install) 2>&1 | tail -1
        # build.sh works offline.
        (cd rust/app && cargo fetch --locked) > "$root/rust-app.log" 2>&1 && bash rust/app/build.sh >> "$root/rust-app.log" 2>&1 || { tail -40 "$root/rust-app.log" | cut -c1-400; exit 1; }
    fi
    (cd packages/Loom/Devkit/desktop && LOOM_HOST_AVX2=0 CARGO_PROFILE_RELEASE_LTO=false bash ./package.sh) > "$root/desk.log" 2>&1 || { tail -40 "$root/desk.log" | cut -c1-400; exit 1; }
    mkdir -p "$root/desk" && cp -R packages/Loom/Devkit/desktop/dist/LoomDesktop/. "$root/desk/" && echo "$loom" > "$root/desk/loom"
fi
echo "LoomDesktop of $loom ready after $SECONDS s"

# All pages of the package, or the one after the slash.
page= ; case "$package" in */*) page=${package#*/} package=${package%%/*};; esac
pages="packages/$package/Sources/$package/Loom${page:+/$page.test.loom}" bad=0

run() {
    local log="$root/pages-$1.log" result
    "$root/desk/LoomDesktop" --test "$pages" --prelude packages/LoomTelegram/Sources/LoomTelegram/Resources/prelude.loom --strings Telegram-Mac/en.lproj/Localizable.strings > "$log" 2>&1; result=$?
    echo "== $package $page, $2: exit $result after $SECONDS s, $(cat $(find "$pages" -name '*.test.loom') | grep -c '^test ') tests in $(find "$pages" -name '*.test.loom' | wc -l) files"
    cut -c1-600 "$log" | tail -60
    return $result
}

for sha in "$@"; do
    git cat-file -e "$sha^{commit}" 2>/dev/null || git fetch -q --depth 1 "https://github.com/$GITHUB_REPOSITORY" "$sha" || git fetch -q --depth 1 origin "$sha" || exit 1
    git checkout -q -f "$sha" || exit 1
    [ "$(git rev-parse "$sha:packages/Loom")" = "$loom" ] || { echo "$sha needs another Loom"; exit 1; }
    run "${sha:0:8}" "${sha:0:8}" || bad=1
done
# A new test must fail on the page as it was.
if [ -n "$page" ] && [ $# = 2 ]; then
    git checkout -q -f "$1" && git checkout -q "$2" -- "packages/$package/Sources/$package/Loom/$page.loom" || exit 1
    run old-page "the tests of ${1:0:8} on the page of ${2:0:8}, where failures are expected"
fi
exit $bad
