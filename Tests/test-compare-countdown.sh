#!/bin/bash
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
script="$(dirname "$0")/compare-countdown.sh"
for root in "$tmp/main checkout" "$tmp/candidate"; do
    mkdir -p "$root/App/Camera.xcodeproj"
    git init -q "$root"
    git -C "$root" -c user.name=Test -c user.email=test@example.invalid commit -qm init --allow-empty
done
cat > "$tmp/xcodebuild" <<'MOCK'
#!/bin/bash
count=$MAIN
[[ $2 == */candidate/* ]] && count=$CANDIDATE
echo "Test Case '-[CameraUITests.CameraUITests testOther]' passed (1 seconds)."
for ((i=0; i<count; i++)); do
    echo "Test Case '-[CameraUITests.CameraUITests testSelfTimerCountsDownCancelsAndTakesPhoto]' passed (4 seconds)."
done
exit "$BUILD_STATUS"
MOCK
chmod +x "$tmp/xcodebuild"
export PATH="$tmp:$PATH" TMPDIR="$tmp"
check() {
    local result=0
    MAIN=$1 CANDIDATE=$2 BUILD_STATUS=$3 bash "$script" "$tmp/main checkout" "$tmp/candidate" mock > "$tmp/log" 2>&1 || result=$?
    [[ $result == "$4" && -s "$(sed -n 's/^Results: //p' "$tmp/log")/candidate.sha" ]] || { cat "$tmp/log"; exit 1; }
}
check 20 20 0 0
check 0 20 0 1
check 20 19 0 1
check 21 20 0 1
check 20 20 65 1
