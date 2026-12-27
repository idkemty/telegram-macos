#!/bin/bash
# lints.sh <folder> <commit>...: tools/lint-deps and tools/lint-loom-check of the repository at each commit. <folder>/t is a checkout of the first one.
set -uo pipefail
root=$1; shift
cd "$root/t"
git submodule update -q --init --depth 1 -- tools/agent-harness || exit 1
for sha in "$@"; do
    git cat-file -e "$sha^{commit}" 2>/dev/null || git fetch -q --depth 1 "https://github.com/$GITHUB_REPOSITORY" "$sha" || git fetch -q --depth 1 origin "$sha" || exit 1
    git checkout -q -f "$sha" && git submodule update -q --init --depth 1 -- packages/Loom tools/agent-harness || exit 1
    for lint in lint-deps lint-loom-check; do
        python3 -B "tools/$lint" --ci > "$root/$lint-${sha:0:8}.log" 2>&1; result=$?
        echo "== $lint at ${sha:0:8}: exit $result after $SECONDS s"; cut -c1-400 "$root/$lint-${sha:0:8}.log" | tail -40
    done
done
# Without the time it took.
for lint in lint-deps lint-loom-check; do
    for sha in "$@"; do sed -E 's/ in [0-9.]+ s//' "$root/$lint-${sha:0:8}.log" | git hash-object --stdin; done | sort -u | wc -l | sed "s/^ */$lint: different answers: /"
done
