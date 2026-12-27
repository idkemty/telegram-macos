#!/bin/bash
# package.sh after|before: the tests of the selection in the package itself on Linux.
source "$(dirname "$0")/common.sh"
[ "$1" = after ] && at "$AFTER" || at "$BEFORE"
cd "$loom"
build "tests-$1" swift build --build-tests && tests "$1" "$classes"
