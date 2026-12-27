#!/bin/bash
# build.sh <folder>: builds <folder>/t with its own build.py and leaves a debug app that needs no checkout in <folder>/app.
set -uo pipefail
root=$1; cd "$root/t"
python="$(command -v python3 || command -v python)"
[ "$RUNNER_OS" = Windows ] && python=python
# Only for this check: since 585ff7f8 one line of the app names something that the pinned Loom doesn't have yet, so loom doesn't build on
# Linux and Windows. Without it the line is what it was before that commit.
input=packages/TelegramHost/Sources/TelegramStart/WindowInput.swift
if grep -q LoomHostPointerButtons "$input" && ! grep -rq 'enum LoomHostPointerButtons' packages/Loom/Sources; then
    sed -i 's/ | LoomHostPointerButtons\.pressed//' "$input" && git diff -- "$input"
fi
# The call library first and alone: it is what fails most, and its messages lie in files of its own.
calls="core-xprojects/calls/build/x64"
[ -e "$calls/unfinished" ] && rm -rf "$calls"
if [ "$RUNNER_OS" = Windows ]; then
    "$python" -B core-xprojects/calls/calls_windows.py "$root/t/core-xprojects/calls/build" --jobs 4 --arch x64 > "$root/calls.log" 2>&1; result=$?
    echo "Call library ended with $result after $SECONDS s"
    if [ $result != 0 ]; then
        tail -8 "$root/calls.log"
        for log in $(grep -oE '[a-z0-9]+ failed, see' "$root/calls.log" | cut -d' ' -f1); do echo "== $log"; tail -40 "$calls/build/$log.log" | cut -c1-400; cp "$calls/build/$log.log" "$root/calls-$log.log"; done
        exit 1
    fi
fi
"$python" -B tools/engine/stage.py "$root/e" > "$root/stage.log" 2>&1 || { tail -40 "$root/stage.log"; exit 1; }
rm -rf "$root"/e/cache/lean-*
echo "Engine staged after $SECONDS s"

# The rest of the job needs time as well: what is ready by then goes into the cache, and the next run goes on from there.
limit=${BUILD_SECONDS:-16200}
for try in 1 2 3 4 5; do
    timeout --kill-after=60 $((limit > SECONDS ? limit - SECONDS : 1)) "$python" -B packages/TelegramHost/build.py --engine "$root/e" --scratch "$root/b" > "$root/build-$try.log" 2>&1; result=$?
    echo "Try $try ended with $result after $SECONDS s"
    [ $result = 0 ] && break
    if [ $SECONDS -ge "$limit" ]; then
        echo "Out of time after $SECONDS s, the next run goes on"
        [ "$RUNNER_OS" = Windows ] && for left in swift-build swift-driver swift-frontend swiftc clang cargo rustc python; do taskkill //F //IM "$left.exe" > /dev/null 2>&1; done
        echo "part=true" >> "$GITHUB_OUTPUT"; du -sh "$root/b" "$root/e"
        break
    fi
    sed 's/\x1b\[[0-9;]*m//g' "$root/build-$try.log" | grep -aE 'error[: ]|fatal|FAILED|Error [0-9]' | sort -u | cut -c1-400 | head -40
    tail -25 "$root/build-$try.log" | cut -c1-400
    df -h "$root/"
done
# A library that didn't get ready must not go into the cache.
find core-xprojects -path '*/build/*' -name 'unfinished' 2>/dev/null
[ $result = 0 ] || exit 1
du -sh "$root/b" "$root/e"

program="$(tail -1 "$root/build-$try.log" | tr -d '\r')"
[ "$RUNNER_OS" = Windows ] && program="$(cygpath -u "$program")"
output="$(dirname "$program")"
mkdir -p "$root/app"
skip=(); for ending in o obj a lib exp pdb swiftmodule swiftdoc swiftsourceinfo build product; do skip+=(--exclude="*.$ending"); done
tar chf - "${skip[@]}" --exclude=ModuleCache --exclude=index -C "$output" . | tar xf - -C "$root/app"
if [ "$RUNNER_OS" = Linux ]; then
    cp -L core-xprojects/calls/build/x64/lib/*.so* packages/Loom/Devkit/gpui/target/release/*.so "$root/app/"
    cp -Ln "$root"/e/native/target/release/*.so "$root/app/" 2>/dev/null
    LD_LIBRARY_PATH="$root/app" ldd "$root/app/Telegram" | grep -vE '=> /(usr/)?lib/' | head -40
    # The Swift libraries that the program asks for.
    swift="$(dirname "$(dirname "$(command -v swift)")")/lib/swift/linux"
    cp -Ln "$swift"/*.so "$root/app/"
fi
du -sh "$root/app"; ls "$root/app" | wc -l
