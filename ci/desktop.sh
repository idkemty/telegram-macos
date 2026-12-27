#!/bin/bash
# desktop.sh after|before: the tests of LoomDesktop on Linux. "before" also runs the new test on the old code, where it must fail.
source "$(dirname "$0")/common.sh"
desktop="$loom/Devkit/desktop" file=Devkit/desktop/Tests/LoomDesktopTests/TextSelectionTests.swift
filter='\.(\w*Selection\w*|FirstLineIndentTests|DesktopStageTests|FieldTests)/'
export CARGO_PROFILE_RELEASE_LTO=false LD_LIBRARY_PATH="$loom/Devkit/gpui/target/release"
[ "$1" = after ] && at "$AFTER" || at "$BEFORE"
cd "$loom/Devkit/gpui" && build gpui cargo rustc --release --locked --lib --crate-type cdylib --features capture || exit 1
cd "$desktop"
build "tests-$1" swift build --build-tests || exit 1
tests "$1" "$filter"; result=$?
if [ "$1" = before ]; then
    git -C "$loom" checkout -q "$AFTER" -- "$file"
    # The old function takes the metrics of the line in place of the space below it.
    sed -i 's/lineHeight: height, below: below)/lineHeight: height, metrics: metrics)/' "$loom/$file"
    echo "== The new test on the old code:"; git -C "$loom" diff HEAD -- "$file"
    build tests-new-test swift build --build-tests && tests new-test '\.TextSelectionTests/' && { echo "The new test passes on the old code"; result=1; }
    grep -qa "testABigLineIsSelectedWithinItsText' failed" "$out/new-test.log" && echo "The new test fails on the old code, as it should"
fi
exit $result
