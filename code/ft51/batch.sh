#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
run_arm(){
 local file
 file=$(mktemp "$HOME/harq_research/backup/ft_batch.XXXXXX")
 bash run.sh "$1" "$2" | tee "$file"
 grep -qx TRACE_CHECK_OK "$file"
 LAST=$file
 sleep 4
}
run_arm native 16
run_arm native 32
run_arm 4,5,0 16
A=$(sed -n 's/^STRICT_MODE=//p' "$LAST")
run_arm 4,5,0 32
B=$(sed -n 's/^STRICT_MODE=//p' "$LAST")
[[ -n $A && $A == "$B" ]] || { echo CALIBRATION_MISMATCH; exit 1; }
profile(){ grep '^MCS PRB' "$1" | cut -d ')' -f1; }
echo "Calibration matched at $A"
run_arm "$A" 32
X=$(profile "$LAST")
run_arm "$A" 16
[[ $X == "$(profile "$LAST")" ]] || { echo PROFILE_MISMATCH; exit 1; }
echo STRICT_PAIR_OK
