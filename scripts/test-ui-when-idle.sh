#!/bin/bash
# Runs the UI tests only while the owner is away from the Mac.
#
# UI tests drive the real mouse and keyboard, so they can't share the machine
# with a person. This waits until nobody has touched the mouse or keyboard for
# IDLE_MINUTES (default 10) with the screen unlocked, warns with a notification,
# waits one more minute, and starts only if the Mac is still untouched.
#
#   scripts/test-ui-when-idle.sh                         # whole UI suite
#   scripts/test-ui-when-idle.sh testPin testUnpin       # just these tests
#   IDLE_MINUTES=5 REPEAT=2 scripts/test-ui-when-idle.sh testPin
#
# The log and a failure summary land in build/ui-test-runs/.

set -uo pipefail
cd "$(dirname "$0")/.."

IDLE_MINUTES="${IDLE_MINUTES:-10}"
REPEAT="${REPEAT:-1}"
GRACE_SECONDS=60
OUT_DIR="build/ui-test-runs"
mkdir -p "$OUT_DIR"
STAMP="$(date +%Y%m%d-%H%M%S)"
LOG="$OUT_DIR/$STAMP.log"
SUMMARY="$OUT_DIR/$STAMP-summary.txt"

idle_seconds() {
  ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {print int($NF / 1000000000); exit}'
}

screen_locked() {
  swift -e 'import CoreGraphics
let d = CGSessionCopyCurrentDictionary() as? [String: Any] ?? [:]
print((d["CGSSessionScreenIsLocked"] as? Bool) == true ? "yes" : "no")' 2>/dev/null
}

notify() {
  osascript -e "display notification \"$1\" with title \"Clipio 测试\"" >/dev/null 2>&1 || true
}

only_testing=()
if [ "$#" -eq 0 ]; then
  only_testing=(-only-testing:ClipioUITests)
else
  for t in "$@"; do only_testing+=("-only-testing:ClipioUITests/ClipioUITests/$t"); done
fi

# Build first; compiling never touches the mouse or keyboard.
echo "Building tests…"
if ! xcodebuild -project Clipio.xcodeproj -scheme Clipio \
  -derivedDataPath "${TMPDIR:-/tmp}/clipio-ui-tests" build-for-testing \
  CLIPIO_APP_BUNDLE_IDENTIFIER=com.clipio.app.uitesting \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES >"$LOG" 2>&1; then
  echo "Build failed; see $LOG"
  exit 1
fi

while true; do
  echo "Waiting until the Mac has been untouched for ${IDLE_MINUTES} min (now: $(idle_seconds)s)…"
  while [ "$(idle_seconds)" -lt $((IDLE_MINUTES * 60)) ] || [ "$(screen_locked)" = "yes" ]; do
    sleep 30
  done
  notify "1 分钟后开始界面测试，会动鼠标键盘。碰一下鼠标就会推迟。"
  sleep "$GRACE_SECONDS"
  if [ "$(idle_seconds)" -ge $((IDLE_MINUTES * 60 + GRACE_SECONDS - 5)) ] && [ "$(screen_locked)" = "no" ]; then
    break
  fi
  echo "Someone came back; waiting again."
done

echo "Starting UI tests at $(date +%H:%M)."
for run in $(seq 1 "$REPEAT"); do
  echo "=== run $run ===" >>"$LOG"
  xcodebuild -project Clipio.xcodeproj -scheme Clipio \
    -derivedDataPath "${TMPDIR:-/tmp}/clipio-ui-tests" test-without-building \
    "${only_testing[@]}" \
    CLIPIO_APP_BUNDLE_IDENTIFIER=com.clipio.app.uitesting \
    CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES >>"$LOG" 2>&1
done

{
  echo "Finished $(date '+%F %H:%M'), $REPEAT run(s)"
  echo "Passed: $(grep -c "Test Case .* passed" "$LOG")"
  echo "Failed: $(grep -c "Test Case .* failed" "$LOG")"
  grep -E "error: -\[|Test Case .* failed" "$LOG" | sed 's/^.*ClipioUITests\.ClipioUITests /  /'
} >"$SUMMARY"
cat "$SUMMARY"
notify "界面测试跑完了，可以用电脑了。"
