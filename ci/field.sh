#!/bin/bash
# field.sh <before> <after>: the text field of the Mac app built without the Telegram engine, before and after a change, on one machine.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)" work="$RUNNER_TEMP/t" out="$RUNNER_TEMP/out" bad=0
mkdir -p "$out"
sw_vers; uname -m; xcodebuild -version; swift --version 2>&1 | head -2
git init -q "$work" && cd "$work" || exit 1
git remote add origin https://github.com/TelegramMessenger/telegram-macos
for sha in "$@"; do git fetch -q --depth 1 "https://github.com/$GITHUB_REPOSITORY" "$sha" || git fetch -q --depth 1 origin "$sha" || exit 1; done
git config --global url.https://github.com/.insteadOf git@github.com:

echo "== The new line alone, by the oldest macOS it is compiled for"
for target in x86_64-apple-macosx10.13 x86_64-apple-macosx10.14 arm64-apple-macosx11.0; do
    if swiftc -typecheck -target "$target" "$here/line.swift" > "$out/line-$target.log" 2>&1; then echo "$target: compiles"; else echo "$target: $(grep -aoE 'error: .*' "$out/line-$target.log" | sort -u | tr '\n' ';')"; fi
done

echo "== The same line in a test of a package for macOS 10.13"
swift test --package-path "$here/LineCheck" --scratch-path "$RUNNER_TEMP/p-line" -v > "$out/line.log" 2>&1; result=$?
targets() { grep -aE "module-name $1 " "$out/line.log" | grep -oE -- '-target [^ ]+' | sort -u | tr '\n' ' '; }
echo "exit $result; the library is compiled with $(targets LineCheck), its tests with $(targets LineCheckTests)"
grep -aE "error: |^Test Case .*(passed|failed)" "$out/line.log" | sort -u | cut -c1-300
[ $result = 0 ] || bad=1

errors() { grep -aE 'error: |fatal|[Uu]ndefined' "$1" | sort -u | cut -c1-400 | head -30 | sed 's/^/    /'; }
build() { # <label> <package> [options]
    local label=$1 package=$2 try log; shift 2
    for try in 1 2; do
        log="$out/$label-$package-$try.log"
        swift build --package-path "packages/$package" --scratch-path "$RUNNER_TEMP/p" "$@" > "$log" 2>&1 && { echo "$label $package: built after $SECONDS s"; return 0; }
        echo "$label $package: try $try failed after $SECONDS s"; errors "$log"
    done
    bad=1; return 1
}

label=before
for sha in "$@"; do
    echo "== $label: $sha"
    git checkout -q -f "$sha" || exit 1
    git submodule update -q --init --depth 1 -- packages/Loom || exit 1
    echo "Loom $(git -C packages/Loom rev-parse HEAD)"
    if [ $label = before ]; then
        (cd rust && rustup show active-toolchain || rustup toolchain install) 2>&1 | tail -1
        export CARGO_PROFILE_RELEASE_LTO=off CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16 CARGO_PROFILE_RELEASE_OPT_LEVEL=1 # Only for a quicker check.
        { (cd rust/app && cargo fetch --locked) && bash rust/app/build.sh; } > "$out/rust.log" 2>&1 || { tail -40 "$out/rust.log" | cut -c1-400; exit 1; }
        echo "Rust part of the app ready after $SECONDS s"
    fi
    # Only for this check, on both sides: with an SDK of macOS 26 PlatformMac doesn't compile for 10.13 (MacSystemServices.swift), with or without the change.
    # An SDK of macOS 27 compiles for 12.0 anyway.
    sed -i '' 's/\.macOS(\.v10_13)/.macOS(.v10_15)/' packages/PlatformMac/Package.swift packages/Strings/Package.swift
    git diff --stat -- packages/PlatformMac packages/Strings

    # The real files of the field, beside one stub for the shortcuts of its menu.
    check=packages/EditorCheck
    rm -rf $check && cp -R "$here/EditorCheck" $check
    cp packages/LoomAppKit/Sources/LoomAppKit/{TextEditor,TextFlow,TextLine}.swift packages/SharedCore/Sources/LoomSignalBridge/HostedTextEditor.swift $check/Sources/EditorCheck/
    export HAS_IS_DARK="$(grep -c 'var isDark' $check/Sources/EditorCheck/TextEditor.swift)"
    echo "$label: TextEditor.swift $(shasum -a 256 $check/Sources/EditorCheck/TextEditor.swift | cut -c1-12), isDark there: $HAS_IS_DARK"
    if build $label EditorCheck --build-tests; then
        swift test --skip-build --package-path $check --scratch-path "$RUNNER_TEMP/p" > "$out/$label-tests.log" 2>&1; result=$?
        grep -aE "^Test Case.*(passed|failed|skipped)|error: |[Ff]atal|Executed" "$out/$label-tests.log" | cut -c1-300 | sed 's/^/    /'
        echo "$label tests: exit $result"
        [ $result = 0 ] || bad=1
    fi
    label=after
done
exit $bad
