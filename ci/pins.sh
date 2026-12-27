#!/bin/bash
# pins.sh <before> <after>: the tests of pinned rows on one Mac, before and after a change, with the Xcode that is the default there.
set -uo pipefail
loom="$RUNNER_TEMP/loom" out="$RUNNER_TEMP/out" bad=0 label=before
mkdir -p "$out"
sw_vers; uname -m; xcodebuild -version; swift --version 2>&1 | head -2
git init -q "$loom" && cd "$loom" || exit 1
for sha in "$@"; do git fetch -q --depth 1 "https://github.com/idkemty/Loom" "$sha" || git fetch -q --depth 1 https://github.com/TelegramMessenger/Loom "$sha" || exit 1; done
flags=(-Xswiftc -Xfrontend -Xswiftc -disable-round-trip-debug-types)
suites='^(LoomUITests\.RowPinsTests|LoomTests\.RowPinPlanTests|LoomUIPortableTests\.(RowPinPlanTests|ListPinsTests))/'
for sha in "$@"; do
    git checkout -q -f "$sha" && echo "== $label: $(git log -1 --format='%H %s')" || exit 1
    # Only for this check, on both sides: this file uses LoomViewWindow, which main has only for Linux and Windows, so the tests don't build on a Mac.
    rm Tests/LoomUIPortableTests/LoomViewSharedTests.swift
    built=1
    for try in 1 2; do
        swift build --product LoomPackageTests "${flags[@]}" > "$out/$label-build-$try.log" 2>&1 && { built=0; break; }
        echo "$label: try $try of the build failed"; grep -aE 'error[:\[]|fatal|[Uu]ndefined' "$out/$label-build-$try.log" | sort -u | cut -c1-400 | head -30
    done
    echo "$label: build ended with $built after $SECONDS s"
    if [ $built = 0 ]; then
        # Three times, to tell a test that depends on the time from one that always fails.
        for run in 1 2 3; do
            log="$out/$label-$run.log"
            swift test --skip-build --filter "$suites" "${flags[@]}" > "$log" 2>&1; result=$?
            echo "-- $label, run $run: exit $result after $SECONDS s"
            grep -aE "^Test Case .*' (passed|failed|skipped)" "$log" | sed -E "s/^Test Case '-\[([^ ]+) [^]]*\]' (passed|failed|skipped).*/\1 \2/" | sort | uniq -c
            grep -aE "error: |[Ff]atal error|^Test Case .*' (failed|skipped)|Exited with|crash" "$log" | cut -c1-500 | sed 's/^/   /' | head -60
            grep -qa '^Test Case' "$log" || tail -8 "$log"
            [ $result = 0 ] || bad=1
        done
    else
        bad=1
    fi
    label=after
done
exit $bad
