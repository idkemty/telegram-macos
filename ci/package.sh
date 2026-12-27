#!/bin/bash
# The tests of the selection in the package itself on Linux, with the change and without it.
source "$(dirname "$0")/common.sh"
cd "$loom"; bad=0
for side in after before; do
    [ $side = after ] && at "$AFTER" || at "$BEFORE"
    build "tests-$side" swift build --build-tests && tests "$side" 'Selection|TextLineGeometryTests|HostTextTiles|HostTextPlan' || bad=1
done
exit $bad
