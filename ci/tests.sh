#!/bin/bash
# tests.sh <folder> <package>[/lean][@<commit>]: builds and runs the tests of packages/<package> of the checkout in <folder>/t, one class after
# the other. With a commit the Sources of the package are the ones of that commit, to see that a new test fails without the change.
# With /lean the package is built without the engine, as on a machine that has none; then also the tests of the Rust part of the app whose
# names contain $CARGO_TESTS, if it's set.
set -uo pipefail
root=$1 package=${2%@*} old=; [ "$package" = "$2" ] || old=${2#*@}
lean=; [ "$package" = "${package%/lean}" ] || { lean=1; package=${package%/lean}; }
cd "$root/t"
if [ -n "$old" ]; then
    git fetch -q --depth 1 "https://github.com/$GITHUB_REPOSITORY" "$old" || git fetch -q --depth 1 origin "$old" || exit 1
    git checkout -q "$old" -- "packages/$package/Sources" && echo "The sources of ${old:0:8} instead of:" && git diff --cached --stat || exit 1
fi
# Only for this check: memfd_create needs this header on Linux alone, and Windows has none.
memory=packages/AIAssistantUI/Tests/DuckMemory/DuckMemory.c
if [ "$RUNNER_OS" = Windows ] && [ "$package" = AIAssistantUI ]; then
    sed -i 's|^#include <sys/mman.h>\(\r\?\)$|#if defined(__linux__)\n#include <sys/mman.h>\n#endif|' "$memory" && git diff -- "$memory"
fi
# What the app is linked with, as packages/TelegramHost/build.py sets it, when a build of the app left it in the cache.
calls="$root/t/core-xprojects/calls/build/x64"
if [ "$RUNNER_OS" = Linux ] && [ -e "$calls/lib/libcall_engine.so" ]; then
    export CLIENT_CALLS_LIBRARY="$calls/lib" VOICE_OPUS_LIBRARY="$calls" LD_LIBRARY_PATH="$calls/lib"; echo "With the call library of an earlier build"
fi
python="$(command -v python3 || command -v python)"
flags=()
[ "$RUNNER_OS" = Windows ] && python=python && flags=(-Xcxx -D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH)
if [ -z "$lean" ]; then
"$python" -B tools/engine/stage.py "$root/e" > "$root/stage.log" 2>&1 || { tail -40 "$root/stage.log"; exit 1; }
rm -rf "$root"/e/cache/lean-*
export TELEGRAM_ENGINE="$root/e"
cargo build --release --manifest-path "$root/e/native/Cargo.toml" > "$root/cargo.log" 2>&1 || { tail -40 "$root/cargo.log"; exit 1; }
echo "Engine ready after $SECONDS s"
else
    export LOOM_PORTABLE=1; unset TELEGRAM_ENGINE
fi
# The Rust part of the app is a library of its own. A program with the engine expects it in the library of the window, which the tests
# of a package don't have, so they are linked with it here.
if [ -f rust/app/build.sh ]; then
    (cd rust && rustup show active-toolchain || rustup toolchain install) 2>&1 | tail -1
    # build.sh works offline.
    (cd rust/app && cargo fetch --locked) > "$root/rust-app.log" 2>&1 && bash rust/app/build.sh >> "$root/rust-app.log" 2>&1 || { tail -40 "$root/rust-app.log" | cut -c1-400; exit 1; }
    if [ -n "$lean" ]; then
        : # Without the engine packages/TelegramRust links the library itself.
    elif [ "$RUNNER_OS" = Windows ]; then
        for library in "$(cygpath -m "$PWD/rust/app/build/loom_bridge.lib")" ntdll.lib userenv.lib ws2_32.lib dbghelp.lib; do flags+=(-Xlinker "$library"); done
    else
        flags+=(-Xlinker "$PWD/rust/app/build/libloom_bridge.a")
    fi
    echo "Rust part of the app ready after $SECONDS s"
fi

bad=0 none=
if [ -n "$lean" ] && [ -n "${CARGO_TESTS:-}" ]; then
    (cd rust/app && cargo test --locked "$CARGO_TESTS") > "$root/cargo-tests.log" 2>&1; result=$?
    echo "cargo test $CARGO_TESTS: exit $result after $SECONDS s"
    grep -aE '^test |^test result|^error' "$root/cargo-tests.log" | cut -c1-300
    [ $result = 0 ] || { bad=1; tail -30 "$root/cargo-tests.log" | cut -c1-400; }
fi

all=(--package-path "packages/$package" --scratch-path "$root/p" "${flags[@]}")
for try in 1 2 3 4 5; do
    swift build --build-tests "${all[@]}" > "$root/tests-build-$try.log" 2>&1; result=$?
    echo "Try $try ended with $result after $SECONDS s"
    [ $result = 0 ] && break
    errors() { sed 's/\x1b\[[0-9;]*m//g' "$root/tests-build-$1.log" | grep -aE 'error: |fatal|undefined' | grep -v 'nonzero exit code' | sort -u; }
    errors $try | cut -c1-400 | head -30
    # The same errors twice are no accident.
    [ $try -gt 1 ] && [ "$(errors $try)" = "$(errors $((try - 1)))" ] && break
done
[ $result = 0 ] || grep -q 'no tests found' "$root"/tests-build-*.log || exit 1

classes="$(swift test list --skip-build "${all[@]}" 2> "$root/list.log" | tr -d '\r' | grep -oE '^\w+\.\w+' | sort -u)"
[ -z "$classes" ] && grep -q 'no tests found' "$root"/*.log && { echo "packages/$package has no tests on this system"; none=1; }
[ -n "$classes$none" ] || { tail -20 "$root/list.log"; exit 1; }
for class in $classes; do
    timeout 600 swift test --skip-build "${all[@]}" --filter "$class/" > "$root/class.log" 2>&1; result=$?
    echo "$class: exit $result; $(grep -aoE 'Executed [1-9][0-9]* tests?, with.*failures?|Test run with [1-9].*' "$root/class.log" | sort -u | tr '\n' ';')"
    if [ $result != 0 ]; then
        bad=1; cp "$root/class.log" "$root/class-$class.log"
        grep -aE 'error: |[Ff]atal|crashed' "$root/class.log" | cut -c1-400 | tail -20 | sed 's/^/    /'
    fi
done
exit $bad
