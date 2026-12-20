#!/usr/bin/env bash

set -Eeuo pipefail

CAM="$HOME/harq_research/campaigns/FT51_final_01"

KIT="$CAM/scripts"

PLAN="$CAM/execution_plan.csv"

LEDGER="$CAM/attempts.tsv"

LIMIT="${1:-40}"

exec 9>"$CAM/campaign.lock"

flock -n 9 || {
    echo "CAMPAIGN_ALREADY_RUNNING"
    exit 1
}

sudo -v

if [[ ! -f "$LEDGER" ]]; then

    printf 'run_id\tpair\tcondition\tattempt\tstatus\tpath\tutc\n' \
      > "$LEDGER"

fi

COUNT=0

while IFS=, read -r ID PAIR POSITION CONDITION MODE HARQ NOISE RATE DELAY
do

    [[ "$ID" == "run_id" ]] && continue

    if [[ -f "$CAM/results/${ID}.json" ]]; then
        echo "SKIP COMPLETED: $ID"
        continue
    fi

    if (( COUNT >= LIMIT )); then
        break
    fi

    if [[ "$MODE" == "native" ]]; then
        PARAM="native"
    else
        PARAM="4,5,0"
    fi

    STAMP=$(date -u +%Y%m%dT%H%M%SZ)

    LOG="$CAM/logs/${ID}_${CONDITION}_${STAMP}.txt"

    ATTEMPT=$(awk -F '\t' -v id="$ID" \
      '$1==id {n++} END {print n+1}' "$LEDGER")

    echo
    echo "========================================"
    echo "RUN_ID=$ID"
    echo "PAIR=$PAIR"
    echo "CONDITION=$CONDITION"
    echo "ATTEMPT=$ATTEMPT"
    echo "UTC=$STAMP"
    echo "========================================"

    sudo -v

    STATUS="RUN_FAILED"

    set +e

    bash "$KIT/run.sh" "$PARAM" "$HARQ" \
      2>&1 | tee "$LOG"

    RC=${PIPESTATUS[0]}

    set -e

    OUT=$(sed -n 's/^RUN_DIR=//p' "$LOG" | tail -1)

    if [[ "$RC" == "0" &&
          -n "$OUT" &&
          -d "$OUT" ]]; then

        if [[ "$MODE" == "fixed51" ]]; then

            if python3 "$KIT/validate_51.py" \
              "$OUT" "$HARQ" 2>&1 | tee -a "$LOG"; then
                STATUS="PROFILE_OK"
            else
                STATUS="FIXED_VALIDATION_FAILED"
            fi

        else
            STATUS="PROFILE_OK"
        fi

        if [[ "$STATUS" == "PROFILE_OK" ]]; then

            if python3 "$KIT/window_metrics.py" \
              "$OUT" "$CONDITION" 2>&1 | tee -a "$LOG"; then

                cp "$OUT/window_metrics.json" \
                  "$CAM/results/${ID}.json"

                STATUS="COMPLETE"

            else
                STATUS="WINDOW_REVIEW_REQUIRED"
            fi
        fi

    fi

    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "$ID" "$PAIR" "$CONDITION" "$ATTEMPT" \
      "$STATUS" "$OUT" "$STAMP" >> "$LEDGER"

    echo "FINAL_STATUS=$STATUS"

    if [[ "$STATUS" != "COMPLETE" ]]; then
        echo "CAMPAIGN_STOPPED_FOR_REVIEW"
        exit 1
    fi

    COUNT=$((COUNT+1))

    echo "COMPLETED_THIS_SESSION=$COUNT"

    sleep 8

done < "$PLAN"

echo "CAMPAIGN_SESSION_FINISHED"

