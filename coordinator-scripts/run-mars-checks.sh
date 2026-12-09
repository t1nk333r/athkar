#!/usr/bin/env bash
# Coordinator-owned Linux checks for the Mars author heads 002/004/007, then the optional red runs.
# Serial; each run takes the lanes through the runners and retries only on a busy lane.
set -u
F=/home/t1nk33r/Projects/athkar-followups
S=$F/coordinator-scripts
EV=$F/evidence-mars
export ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift

for t in 002-adhkar-save 004-reminder-races 007-card-index; do
  mkdir -p "$EV/$t"
  "$S/run-integration-checks.sh" "$F/mars-$t" "$EV/$t"
done

red() { # name, worktree, then the command
  local name=$1 w=$2; shift 2
  mkdir -p "$EV/$name"
  echo "head=$(git -C "$w" rev-parse HEAD) start=$(date -u +%FT%TZ)" | tee "$EV/$name/summary.txt"
  for attempt in $(seq 1 30); do
    local out="$EV/$name/run-$attempt"
    (cd "$w" && "$@" --results "$out") >"$EV/$name/run-$attempt.console" 2>&1
    local rc=$?
    if [ $rc -ne 3 ] || ! grep -q "native lane is busy" "$EV/$name/run-$attempt.console"; then
      echo "$name rc=$rc attempt=$attempt results=$out end=$(date -u +%FT%TZ)" | tee -a "$EV/$name/summary.txt"
      return 0
    fi
    rm -rf "$out"
    sleep 90
  done
  echo "$name LANE-BUSY after 30 attempts $(date -u +%FT%TZ)" | tee -a "$EV/$name/summary.txt"
}
red 002-red "$F/mars-002-red" tools/test-native-models.sh --jobs 2 --filter AdhkarPersistenceTests
red 004-red "$F/mars-004-red" tools/test-native-models.sh --jobs 2 --filter ReminderReplanTests
echo "all done $(date -u +%FT%TZ)" | tee "$EV/all-done.txt"
