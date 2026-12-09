#!/usr/bin/env bash
# Coordinator-owned Linux checks for one integration head. Retries only on exit 3 (lane busy).
set -u
W=$1; EV=$2
export ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift
cd "$W" || exit 2
head=$(git rev-parse HEAD)
[ -z "$(git status --porcelain)" ] || { echo "dirty checkout"; exit 2; }
echo "head=$head start=$(date -u +%FT%TZ)" | tee "$EV/summary.txt"
run() { # name, then the command
  local name=$1; shift
  for attempt in $(seq 1 30); do
    local out="$EV/$name-$attempt"
    "$@" --results "$out" >"$EV/$name-$attempt.console" 2>&1
    local rc=$?
    if [ $rc -ne 3 ] || ! grep -q "native lane is busy" "$EV/$name-$attempt.console"; then
      echo "$name rc=$rc attempt=$attempt results=$out end=$(date -u +%FT%TZ)" | tee -a "$EV/summary.txt"
      return 0
    fi
    rm -rf "$out"
    sleep 90
  done
  echo "$name LANE-BUSY after 30 attempts $(date -u +%FT%TZ)" | tee -a "$EV/summary.txt"
}
run models-debug   tools/test-native-models.sh --jobs 2
run models-release tools/test-native-models.sh --jobs 2 -c release
run core-full      tools/test-native-core.sh --jobs 2
run sdk-app        tools/ios-linux-compile.sh --jobs 2
run sdk-tests      tools/ios-linux-compile.sh --jobs 2 --build-tests
echo "done $(date -u +%FT%TZ)" | tee -a "$EV/summary.txt"
