#!/bin/bash
# macos.sh after|before: the tests of the selection in the package, with the Xcode that the workflow of Loom names.
source "$(dirname "$0")/common.sh"
sudo xcode-select --switch /Applications/Xcode_26.2.app; swift --version; sw_vers
[ "$1" = after ] && at "$AFTER" || at "$BEFORE"
cd "$loom"
flags=(-Xswiftc -Xfrontend -Xswiftc -disable-round-trip-debug-types)
build "tests-$1" swift build --build-tests "${flags[@]}" || exit 1
tests "$1" 'ConnectedShapeTests|HostTextTests|CaptionGeometryTests|Selection' "${flags[@]}"
