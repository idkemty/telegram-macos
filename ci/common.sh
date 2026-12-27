# Sourced by the other scripts: the sources of both commits in $loom, a folder for results in $out, and "tests".
set -uo pipefail
ci="$GITHUB_WORKSPACE/ci" loom="$RUNNER_TEMP/loom" out="$RUNNER_TEMP/out"
mkdir -p "$out"
git init -q "$loom" && git -C "$loom" fetch -q --depth 1 "https://github.com/idkemty/Loom" "$AFTER" "$BEFORE" || exit 1

at() { git -C "$loom" checkout -q -f "$1" && echo "== $(git -C "$loom" log -1 --format='%h %s')"; }

# build <name> <command>...: with a second try; prints the errors of a build that fails.
build() {
    local name=$1; shift
    "$@" > "$out/$name.log" 2>&1 || "$@" > "$out/$name.log" 2>&1 || { grep -aE 'error[:\[]|fatal' "$out/$name.log" | sort -u | cut -c1-400 | head -30; tail -5 "$out/$name.log" | cut -c1-400; echo "$name does not build after $SECONDS s"; return 1; }
    echo "$name built after $SECONDS s"
}

# tests <name> <filter> [option]...: the numbers of tests, and what failed with its message.
tests() {
    local name=$1 filter=$2; shift 2
    swift test --skip-build --filter "$filter" "$@" > "$out/$name.log" 2>&1; local result=$?
    echo "-- $name: exit $result after $SECONDS s; $(grep -aE "^Test Case .*' (passed|failed|skipped)" "$out/$name.log" | sed -E "s/.*' (passed|failed|skipped).*/\\1/" | sort | uniq -c | tr '\n' ' ')"
    grep -aE '^Test Suite .*(passed|failed) at|^Test Suite .* (passed|failed)' "$out/$name.log" | sed -E 's/ at .*//' | sort | uniq -c | sed 's/^/   /'
    grep -aE "error: |[Ff]atal error|^Test Case .* (failed|skipped)|Exited with|crash" "$out/$name.log" | cut -c1-500 | sed 's/^/   /' | head -60
    return $result
}

# The classes of the package: every one with "Selection" in its name, and those that lay out text.
classes='\.(\w*Selection\w*|ConnectedShapeTests|HostTextTests|CaptionGeometryTests|CoreTextBackendTests|TextLineGeometryTests|FirstLineIndentTests)/'
