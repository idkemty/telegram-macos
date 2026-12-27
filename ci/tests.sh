#!/bin/bash
# tests.sh <folder> <package>: builds and runs the tests of packages/<package> of the checkout in <folder>/t, one class after the other,
# and then the tests of its pages, <page>.test.loom.
set -uo pipefail
root=$1 package=$2; cd "$root/t"
python="$(command -v python3 || command -v python)"
flags=()
[ "$RUNNER_OS" = Windows ] && python=python && flags=(-Xcxx -D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH)
"$python" -B tools/engine/stage.py "$root/e" > "$root/stage.log" 2>&1 || { tail -40 "$root/stage.log"; exit 1; }
rm -rf "$root"/e/cache/lean-*
export TELEGRAM_ENGINE="$root/e"
cargo build --release --manifest-path "$root/e/native/Cargo.toml" > "$root/cargo.log" 2>&1 || { tail -40 "$root/cargo.log"; exit 1; }
echo "Engine ready after $SECONDS s"

all=(--package-path "packages/$package" --scratch-path "$root/p" "${flags[@]}")
for try in 1 2 3 4 5; do
    swift build --build-tests "${all[@]}" > "$root/tests-build-$try.log" 2>&1; result=$?
    echo "Try $try ended with $result after $SECONDS s"
    [ $result = 0 ] && break
    sed 's/\x1b\[[0-9;]*m//g' "$root/tests-build-$try.log" | grep -aE 'error: |fatal|undefined' | sort -u | cut -c1-400 | head -30
done
[ $result = 0 ] || grep -q 'no tests found' "$root"/tests-build-*.log || exit 1

bad=0 none=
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

pages="packages/$package/Sources/$package/Loom"
if [ -n "$(find "$pages" -name '*.test.loom' 2>/dev/null | head -1)" ]; then
    bash tools/loom/loom test "$pages" > "$root/pages.log" 2>&1; result=$?
    echo "Pages of $package: exit $result after $SECONDS s"
    grep -aiE 'fail|error' "$root/pages.log" | cut -c1-400 | head -40; tail -3 "$root/pages.log" | cut -c1-400
    [ $result = 0 ] || bad=1
fi
exit $bad
