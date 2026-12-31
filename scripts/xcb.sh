#!/bin/bash
# Run xcodebuild without colliding with another session on this Mac.
#
#   scripts/xcb.sh build
#   scripts/xcb.sh test -only-testing:EtokiTests
#   scripts/xcb.sh test -only-testing:EtokiUITests/DownloadsUITests
#
# It adds the scheme and the simulator, so do not pass -scheme or -destination.
#
# Two runs may go at once, each on its own simulator:
#   main  the seeded iPhone 17 Pro. Anything that runs UI tests waits for this one, and
#         `--main` asks for it by name (for a check that needs the seeded library).
#   side  "Etoki Side Slot", made on first use and holding nothing. Builds and unit tests
#         take it when main is busy.
# There is no third slot and never two UI runs: overlapping UI runs made audits time out.
#
# The main slot is the lock older notes name (`lockf -k /tmp/etoki-xcodebuild.lock ...`), so a
# session still using that command is waited for, and waits for this. One checkout never runs
# twice at once, because both runs would share its DerivedData.
set -euo pipefail

MAIN_LOCK=${ETOKI_MAIN_LOCK:-/tmp/etoki-xcodebuild.lock}
SIDE_LOCK=${ETOKI_SIDE_LOCK:-/tmp/etoki-xcodebuild-side.lock}
XCODEBUILD=${ETOKI_XCODEBUILD:-xcodebuild}
MAIN_DEVICE="iPhone 17 Pro"
SIDE_DEVICE="Etoki Side Slot"
OS=26.5

ROOT=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$ROOT"

needs_main=no
if [ "${1:-}" = "--main" ]; then needs_main=yes; shift; fi
if [ $# -eq 0 ]; then
  echo "usage: scripts/xcb.sh [--main] <xcodebuild arguments>" >&2
  exit 64
fi

tests=no; only_units=no
for arg in "$@"; do
  case $arg in
    -scheme|-destination|-destination=*)
      echo "xcb.sh chooses the scheme and simulator; leave out $arg" >&2; exit 64 ;;
    test|test-without-building) tests=yes ;;
    -only-testing:EtokiTests|-only-testing:EtokiTests/*) only_units=yes ;;
    -only-testing:*) needs_main=yes ;;
  esac
done
# `test` with no -only-testing runs the UI suites too.
if [ $tests = yes ] && [ $only_units = no ]; then needs_main=yes; fi

# The locks live on descriptors of this shell and are released when it ends. They are closed
# for xcodebuild, because the helpers it leaves running would otherwise keep them.
checkout_lock=/tmp/etoki-checkout-$(printf %s "$ROOT" | shasum | cut -c1-12).lock
exec 7>>"$checkout_lock"
lockf -s -t 0 7 || { echo "xcb: waiting for another run in this checkout" >&2; lockf 7; }

slot=""
exec 8>>"$MAIN_LOCK" 9>>"$SIDE_LOCK"
waiting=no
while [ -z "$slot" ]; do
  if lockf -s -t 0 8; then slot=main
  elif [ $needs_main = no ] && lockf -s -t 0 9; then slot=side
  else
    [ $waiting = yes ] || echo "xcb: waiting for a free slot" >&2
    waiting=yes
    # Queue in the kernel when only one slot will do, so waiting runs keep their order.
    if [ $needs_main = yes ]; then lockf 8; slot=main; else sleep 3; fi
  fi
done

if [ $slot = main ]; then
  destination="platform=iOS Simulator,name=$MAIN_DEVICE,OS=$OS"
else
  udid=$(xcrun simctl list devices available | grep -F "    $SIDE_DEVICE (" | grep -oE '[0-9A-F-]{36}' | head -1 || true)
  if [ -z "$udid" ]; then
    udid=$(xcrun simctl create "$SIDE_DEVICE" "$MAIN_DEVICE" "iOS$OS")
    echo "xcb: made the simulator \"$SIDE_DEVICE\"" >&2
  fi
  # Tests can fail their preflight check on a simulator that is still starting.
  xcrun simctl bootstatus "$udid" -b >/dev/null
  destination="platform=iOS Simulator,id=$udid"
  # Left alone, Xcode uses the whole Mac for each run: every core to build, and as many simulator
  # clones as fit. Beside a UI run that starved its test runner until it timed out before the first
  # test (2026-12-31), so this slot takes less.
  set -- "$@" -jobs 4
  if [ $tests = yes ]; then set -- "$@" -maximum-parallel-testing-workers 2; fi
fi

echo "xcb: $slot slot" >&2
status=0
"$XCODEBUILD" -scheme Etoki -destination "$destination" "$@" 7>&- 8>&- 9>&- || status=$?
exit $status
