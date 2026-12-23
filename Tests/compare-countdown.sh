#!/bin/bash
# Usage: bash Tests/compare-countdown.sh MAIN_CHECKOUT PR_CHECKOUT SIMULATOR_UDID
# Run on a Mac with two clean checkouts and the same external load throughout.
set -eu
if [[ $# != 3 || -z "$3" ]]; then
    echo "Expected main checkout, candidate checkout and simulator UDID" >&2
    exit 2
fi
for root in "$1" "$2"; do
    [[ -d "$root/App/Camera.xcodeproj" ]] || exit 2
    [[ -z "$(git -C "$root" status --porcelain)" ]] || exit 2
done
command -v xcodebuild >/dev/null
out=$(mktemp -d "${TMPDIR:-/tmp}/countdown.XXXXXXXX")
echo "Results: $out"
udid=$3
status=0
run_suite() {
    local root=$1 name=$2
    git -C "$root" rev-parse HEAD > "$out/$name.sha"
    if xcodebuild -project "$root/App/Camera.xcodeproj" -scheme Camera \
        -destination "platform=iOS Simulator,id=$udid" \
        -derivedDataPath "$out/$name-build" -resultBundlePath "$out/$name.xcresult" \
        -parallel-testing-enabled NO -test-iterations 20 \
        -only-testing:CameraUITests/CameraUITests/testSelfTimerCountsDownCancelsAndTakesPhoto \
        CODE_SIGNING_ALLOWED=NO test > "$out/$name.log" 2>&1; then
        echo "$name xcodebuild succeeded. Verify iteration count in $out/$name.xcresult"
    else
        echo "$name failed. Inspect $out/$name.log" >&2
        status=1
    fi
}
run_suite "$1" main
run_suite "$2" candidate
exit "$status"
