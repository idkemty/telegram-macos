#!/bin/bash
# LoomDesktop on Linux: the tests of the selection and pictures of page.loom with the change, with its new test on the old band, and without it.
source "$(dirname "$0")/common.sh"
desktop="$loom/Devkit/desktop" bad=0
export CARGO_PROFILE_RELEASE_LTO=false LD_LIBRARY_PATH="$loom/Devkit/gpui/target/release"
fc-list | grep -ci emoji

# side <name>: the tests, and the two pictures of what is checked out.
side() {
    cd "$desktop"
    build "tests-$1" swift build --build-tests || { bad=1; return; }
    tests "$1" 'TextSelectionTests' || bad=1
    tests "$1-others" 'PrimarySelectionTests|WordSelectionTests|SpanBackgroundTests|LineHeightTests|test[A-Za-z]*Selection' || bad=1
    local app; app="$(swift build --show-bin-path)/LoomDesktop"
    "$app" "$ci/page.loom" --size 420x280 --scale 3 --select 20,60,262,60,1 --shot "$out/$1.png" 2>&1 | tail -5
    "$app" "$ci/page.loom" --size 420x280 --scale 3 --select 20,160,340,160,1 --shot "$out/$1-line-2.png" 2>&1 | tail -5
    ls -l "$out"/$1*.png
}

at "$AFTER" || exit 1
cd "$loom/Devkit/gpui" && build gpui cargo rustc --release --locked --lib --crate-type cdylib --features capture || exit 1
side after
python3 - "$loom/Sources/LoomCore/SelectionShapeModel.swift" <<'P' && echo "== The change with the old band" && side old-band
import re, sys
path = sys.argv[1]
text = open(path).read()
new, count = re.subn(r"        let below = ceil.*?\n    }\n", "        (baseline - lineHeight + lineHeight * 0.12, lineHeight + ceil(metrics.descent - metrics.leading))\n    }\n", text, count=1, flags=re.S)
assert count == 1
open(path, "w").write(new)
P
git -C "$loom" diff
at "$BEFORE" && { cd "$loom/Devkit/gpui" && build gpui-before cargo rustc --release --locked --lib --crate-type cdylib --features capture; side before; }
exit $bad
