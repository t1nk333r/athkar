#!/usr/bin/env bash
# Merge one stacked PR into main at an exact head. Stops on any mismatch.
set -euo pipefail
N=$1; EXPECT=$2; R=t1nk333r/athkar
LOG=/home/t1nk33r/Projects/athkar-followups/merge-log.txt
j=$(gh pr view "$N" --repo $R --json headRefOid,baseRefName,isDraft,state,title)
head=$(jq -r .headRefOid <<<"$j"); base=$(jq -r .baseRefName <<<"$j"); title=$(jq -r .title <<<"$j")
[ "$(jq -r .state <<<"$j")" = OPEN ] || { echo "#$N not open"; exit 1; }
[ "$head" = "$EXPECT" ] || { echo "#$N head $head != expected $EXPECT"; exit 1; }
git -C /home/t1nk33r/athkar fetch -q origin main
main=$(git -C /home/t1nk33r/athkar rev-parse origin/main)
# Gate: merging this head into current main must give exactly the tested head tree.
mt=$(git -C /home/t1nk33r/athkar merge-tree --write-tree "$main" "$head") || { echo "#$N conflicts with main $main"; exit 1; }
[ "$mt" = "$(git -C /home/t1nk33r/athkar rev-parse "$head^{tree}")" ] || { echo "#$N merge with main $main differs from the tested head tree"; exit 1; }
if [ "$base" != main ]; then gh pr edit "$N" --repo $R --base main >/dev/null; echo "#$N retargeted $base -> main"; fi
[ "$(jq -r .isDraft <<<"$j")" = true ] && gh pr ready "$N" --repo $R >/dev/null
for i in $(seq 1 20); do
  st=$(gh pr view "$N" --repo $R --json mergeable,mergeStateStatus --jq '"\(.mergeable) \(.mergeStateStatus)"')
  [ "$st" = "MERGEABLE CLEAN" ] && break; sleep 3
done
[ "$st" = "MERGEABLE CLEAN" ] || { echo "#$N not clean: $st"; exit 1; }
gh pr merge "$N" --repo $R --merge --match-head-commit "$head" \
  --subject "Merge $title (#$N)" \
  --body "Merged at the user's instruction on 2026-10-18, before the iOS device results this PR lists as unrun. Issue #4 tracks device access. Review and Linux evidence are in the PR." >/dev/null
sleep 2
mc=$(gh pr view "$N" --repo $R --json state,mergeCommit --jq '"\(.state) \(.mergeCommit.oid)"')
echo "#$N $title | head $head | was main $main | $mc | $(date -u +%FT%TZ)" | tee -a "$LOG"
