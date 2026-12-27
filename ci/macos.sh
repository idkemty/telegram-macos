#!/bin/bash
# macos.sh after|before: the tests of the selection in the package on a Mac, with the Xcode that is the default there.
source "$(dirname "$0")/common.sh"
swift --version; sw_vers; xcodebuild -version
[ "$1" = after ] && at "$AFTER" || at "$BEFORE"
cd "$loom"
flags=(-Xswiftc -Xfrontend -Xswiftc -disable-round-trip-debug-types)
# Only what the tests need: LoomRenderer of a plain build is for macOS 10.13 and doesn't compile there with an SDK of macOS 26.
build "tests-$1" swift build --product LoomPackageTests "${flags[@]}" || build "all-$1" swift build --build-tests "${flags[@]}" || exit 1
tests "$1" "$classes" "${flags[@]}"; result=$?
if ! grep -qa "^Test Case" "$out/$1.log"; then
    tail -5 "$out/$1.log"; echo "Once more without --skip-build"
    swift test --filter "$classes" "${flags[@]}" > "$out/build-$1.log" 2>&1; tests "$1" "$classes" "${flags[@]}"; result=$?
fi
exit $result
