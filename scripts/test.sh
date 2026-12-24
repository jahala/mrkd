#!/bin/bash
# Builds and runs the Swift tests, in four processes at once.
#
#   scripts/test.sh                      every test
#   scripts/test.sh FenceScannerTests …  only these classes, in one process
#
# With no arguments it also compiles Sources/Engine on its own, which fails if
# the engine uses anything from the viewer or the app.
#
# The groups share nothing except the find pasteboard, which belongs to the
# whole Mac, so every class that searches is in the first group.
set -uo pipefail
cd "$(dirname "$0")/.."

logs=$(mktemp -d "${TMPDIR:-/tmp}/mrkd-test-logs.XXXXXX")
trap 'rm -rf "$logs"' EXIT

# A failed build prints whole compiler commands. The messages are enough.
if ! swift build --build-tests > "$logs/build" 2>&1; then
    grep -E '^/.*error:' "$logs/build" | sort -u || tail -20 "$logs/build"
    exit 1
fi
bundle=$(find .build/debug/ -maxdepth 1 -name '*.xctest' | head -1)

if [ $# -gt 0 ]; then
    only=$(printf 'mrkdTests.%s,' "$@")
    xcrun xctest -XCTest "${only%,}" "$bundle"
    exit
fi

# Slowest classes first, so that dealing them out in turn gives even groups.
slow='MermaidIntegrationTests ReadingWidthTests MarkdownViewControllerTests LiveReloadTests RenderPipelineTests FileWatcherTests'
groups=('' '' '' '')
n=0
for class in $slow $(sed -nE 's/^.*class ([A-Za-z0-9_]+): (XCTestCase|DocumentTestCase).*/\1/p' Sources/Tests/*.swift); do
    [[ " ${groups[*]} " == *"mrkdTests.$class,"* ]] && continue
    if grep -lE "class $class:" Sources/Tests/*.swift | xargs grep -q 'override var usesFindPasteboard'; then
        group=0
    else
        group=$((1 + n++ % 3))
    fi
    groups[group]+="mrkdTests.$class,"
done

run() {
    local start=$SECONDS status
    xcrun xctest -XCTest "${groups[$1]%,}" "$bundle" > "$logs/$1" 2>&1
    status=$?
    # A crash leaves no "Executed" line, so its last lines are shown instead.
    if [ $status -ne 0 ]; then grep -E 'error:|crashed' "$logs/$1" || tail -20 "$logs/$1"; fi
    echo "group $1: $(grep -E '^[[:space:]]*Executed' "$logs/$1" | tail -1 | xargs) [$((SECONDS - start)) s, exit $status]"
    return $status
}

check_layers() {
    local start=$SECONDS status checkouts=.build/checkouts/swift-cmark
    find Sources/Engine -name '*.swift' -print0 | xargs -0 xcrun swiftc -typecheck \
        -swift-version 5 -target arm64-apple-macosx15.0 \
        -I .build/debug -I rust/mermaid-shim/include \
        -I $checkouts/src/include -I $checkouts/extensions/include > "$logs/layers" 2>&1
    status=$?
    if [ $status -ne 0 ]; then grep error: "$logs/layers" | sort -u; fi
    echo "engine on its own [$((SECONDS - start)) s, exit $status]"
    return $status
}

pids=()
check_layers & pids+=($!)
for i in "${!groups[@]}"; do run "$i" & pids+=($!); done
failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
exit $failed
