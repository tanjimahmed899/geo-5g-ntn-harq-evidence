#!/usr/bin/env bash
set -Eeuo pipefail

# Review copy: the original local test-host IP is deliberately not embedded.
: "${HARQ_CORE_IP:?Export HARQ_CORE_IP before running this script}"

HARQ="${1:?Usage: $0 <16|32> <noise_dB> [rate] [seed|auto]}"
NOISE="${2:?Need target noise, e.g. -1.75}"
RATE="${3:-35K}"
SEED="${4:-auto}"

if [[ "$HARQ" != "16" && "$HARQ" != "32" ]]; then
  echo "ERROR: HARQ must be 16 or 32"
  exit 2
fi

TEMPLATE="$HOME/harq_research/templates/original_geo"
BUILD="$HOME/harq_research/ft_bin"
EXTDN="oai-ext-dn"

STAMP=$(date -u +%Y%m%dT%H%M%SZ)
TAG="harq${HARQ}_noise${NOISE//-/m}_${RATE}_seed${SEED}_${STAMP}"
OUT="$HOME/harq_research/runs/ft/${OAI_FT:?}_${TAG}"

mkdir -p "$HOME/harq_research/runs/ft"
mkdir "$OUT"
echo "$OUT" > "${FT_POINTER:?}"

cp "$TEMPLATE/gnb_geo_harq_on.conf" "$OUT/"
cp "$TEMPLATE/nrue_geo.conf" "$OUT/"

sed -E -i \
  "s/(num_ulharq[[:space:]]*=[[:space:]]*)[0-9]+;/\1${HARQ};/" \
  "$OUT/gnb_geo_harq_on.conf"

sed -E -i \
  "s/(disable_harq[[:space:]]*=[[:space:]]*)[0-9]+;/\10;/" \
  "$OUT/gnb_geo_harq_on.conf"

echo "RUN_DIR=$OUT"
echo "HARQ=$HARQ"
echo "TARGET_NOISE=$NOISE"
echo "RATE=$RATE"
echo "GNB_SEED=$SEED"

sudo -v


stop_owned_modem() {
    local name="$1"
    local sig="$2"
    local pidfile="$OUT/$name.pid"
    local pid
    local exe

    [[ -s "$pidfile" ]] || return 0

    pid=$(cat "$pidfile")
    [[ "$pid" =~ ^[0-9]+$ ]] || return 0

    exe=$(sudo readlink -f "/proc/$pid/exe" 2>/dev/null) || return 0

    if [[ "$exe" == "$BUILD/$name" ]]; then
        sudo kill -s "$sig" "$pid" 2>/dev/null || true
    fi
}

cleanup() {
    set +e
    stop_owned_modem nr-uesoftmodem INT
    sleep 1
    stop_owned_modem nr-softmodem INT
    sleep 3
    stop_owned_modem nr-uesoftmodem TERM
    stop_owned_modem nr-softmodem TERM
    sleep 2
    stop_owned_modem nr-uesoftmodem KILL
    stop_owned_modem nr-softmodem KILL

    if [[ -n "${SERVER_PID:-}" ]]; then
        : # Existing iperf3 server preserved
    fi
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if pgrep -x nr-softmodem >/dev/null ||
   pgrep -x nr-uesoftmodem >/dev/null; then
    echo "STOP: Another modem is running"
    exit 1
fi

if ip link show oaitun_ue1 >/dev/null 2>&1; then
    echo "STOP: Existing UE interface"
    exit 1
fi

cd "$BUILD"


# ============================================================
# Controlled NTN one-way delay override
# Usage:
#   run_delay_hold_once.sh HARQ NOISE RATE SEED DELAY_MS
# ============================================================

DELAY_MS="${5:-238.74}"

read RF_OFFSET TA_COMMON KOFFSET < <(
python3 - "$DELAY_MS" <<'PY_DELAY'
import sys, math

d = float(sys.argv[1])

sample_rate = 7.68e6

# RFsim receive-path delay, samples
rf_offset = math.ceil(sample_rate * d / 1000.0)

# OAI ta-Common-r17:
# UE reconstructs milliseconds as raw * 4.072e-6
ta_common = int(round(d / 4.072e-6))

# mu=0 in this experiment:
# cellSpecificKoffset is integer ms.
# Current validated GEO config uses ceil(2 * one-way delay).
koffset = math.ceil(2.0 * d)

print(rf_offset, ta_common, koffset)
PY_DELAY
)

echo "===== DELAY CONFIG ====="
echo "ONE_WAY_DELAY_MS=$DELAY_MS"
echo "RF_OFFSET_SAMPLES=$RF_OFFSET"
echo "TA_COMMON_RAW=$TA_COMMON"
echo "CELL_SPECIFIC_KOFFSET=$KOFFSET"

python3 - \
  "$OUT/gnb_geo_harq_on.conf" \
  "$OUT/nrue_geo.conf" \
  "$RF_OFFSET" \
  "$TA_COMMON" \
  "$KOFFSET" \
  "$DELAY_MS" <<'PY_CFG'

from pathlib import Path
import re, sys

gnb = Path(sys.argv[1])
ue  = Path(sys.argv[2])

offset = sys.argv[3]
ta     = sys.argv[4]
koff   = sys.argv[5]
delay  = sys.argv[6]

# ============================================================
# SATELLITE_EPHEMERIS_DELAY_PATCH
#
# DELAY_MS is the controlled end-to-end one-way RFsim delay.
#
# For the symmetric transparent-satellite geometry used here:
#
#   feeder-link RTT  = DELAY_MS  -> ta-Common
#   service-link RTT = DELAY_MS  -> N_UE_TA_adj
#
# Therefore total NTN timing advance ~= 2 * DELAY_MS.
#
# N_UE_TA_adj is not configured directly: OAI derives it from
# satellite and UE positions, so adjust satellite ephemeris too.
# ============================================================

import math

C = 299792458.0
POS_STEP_M = 1.3
target_service_rtt_ms = float(delay)

ue_text = ue.read_text()

mpos = re.search(
    r'position0\s*=\s*\{(.*?)\}',
    ue_text,
    flags=re.S
)

if not mpos:
    raise SystemExit(
        "ERROR: position0 block not found in UE config"
    )

block = mpos.group(1)

def get_coord(name):
    m = re.search(
        rf'\b{name}\s*=\s*([-+0-9.eE]+)\s*;',
        block
    )
    if not m:
        raise SystemExit(
            f"ERROR: UE position0.{name} not found"
        )
    return float(m.group(1))

ue_x = get_coord("x")
ue_y = get_coord("y")
ue_z = get_coord("z")

# Current controlled setup uses satellite and UE on the same
# z-axis. Abort instead of silently changing geometry if not true.
if abs(ue_x) > 1e-6 or abs(ue_y) > 1e-6:
    raise SystemExit(
        f"ERROR: expected UE x=y=0 for controlled z-axis geometry; "
        f"got x={ue_x}, y={ue_y}"
    )

# N_UE_TA_adj = 2 * distance / c, expressed in ms.
# Therefore service-link one-way distance is:
service_distance_m = (
    C * target_service_rtt_ms / 2000.0
)

sat_z_m = ue_z + service_distance_m
sat_z_code = int(round(sat_z_m / POS_STEP_M))

if not (-33554432 <= sat_z_code <= 33554431):
    raise SystemExit(
        f"ERROR: satellite Z codepoint {sat_z_code} out of range"
    )

actual_sat_z_m = sat_z_code * POS_STEP_M
actual_service_distance_m = actual_sat_z_m - ue_z

actual_service_rtt_ms = (
    2000.0 * actual_service_distance_m / C
)

expected_total_ta_ms = (
    actual_service_rtt_ms + float(delay)
)

print(
    "EPHEMERIS_TARGET "
    f"UE_Z_M={ue_z:.3f} "
    f"SAT_Z_CODE={sat_z_code} "
    f"SAT_Z_M={actual_sat_z_m:.3f} "
    f"SERVICE_RTT_MS={actual_service_rtt_ms:.6f} "
    f"EXPECTED_TOTAL_TA_MS={expected_total_ta_ms:.6f}"
)

# ---------------- gNB ----------------
s = gnb.read_text()

# Require the existing experiment geometry to be z-axis aligned.
mx = re.search(
    r'(?m)^\s*positionX-r17\s*=\s*(-?\d+)\s*;',
    s
)
my = re.search(
    r'(?m)^\s*positionY-r17\s*=\s*(-?\d+)\s*;',
    s
)

if not mx or not my:
    raise SystemExit(
        "ERROR: satellite X/Y position fields not found"
    )

if int(mx.group(1)) != 0 or int(my.group(1)) != 0:
    raise SystemExit(
        "ERROR: current satellite geometry is not z-axis aligned"
    )

s, nz = re.subn(
    r'(?m)^(\s*positionZ-r17\s*=\s*)-?\d+(\s*;)',
    rf'\g<1>{sat_z_code}\g<2>',
    s
)

if nz != 1:
    raise SystemExit(
        f"ERROR: positionZ-r17 replacements={nz}"
    )

print(
    f"EPHEMERIS_PATCH_OK "
    f"positionZ_replacements={nz}"
)

s, n1 = re.subn(
    r'(?m)^(\s*cellSpecificKoffset_r17\s*=\s*)\d+(\s*;)',
    rf'\g<1>{koff}\g<2>',
    s
)

s, n2 = re.subn(
    r'(?m)^(\s*ta-Common-r17\s*=\s*)\d+(\s*;).*?$',
    rf'\g<1>{ta}\g<2> # {delay} ms',
    s
)

s, n3 = re.subn(
    r'(?m)^(\s*prop_delay\s*=\s*)[-+0-9.eE]+(\s*;)',
    r'\g<1>0\g<2>',
    s
)

s, n4 = re.subn(
    r'(?m)^(\s*offset\s*=\s*)\d+(\s*;)',
    rf'\g<1>{offset}\g<2>',
    s
)

if n1 != 1:
    raise SystemExit(f"ERROR: gNB Koffset replacements={n1}")

if n2 != 1:
    raise SystemExit(f"ERROR: gNB ta-Common replacements={n2}")

if n3 != 1:
    raise SystemExit(f"ERROR: gNB prop_delay replacements={n3}")

if n4 < 2:
    raise SystemExit(f"ERROR: gNB channel offsets replacements={n4}")

gnb.write_text(s)

# ---------------- UE ----------------
s = ue.read_text()

s, n5 = re.subn(
    r'(?m)^(\s*offset\s*=\s*)\d+(\s*;)',
    rf'\g<1>{offset}\g<2>',
    s
)

if n5 < 2:
    raise SystemExit(f"ERROR: UE channel offsets replacements={n5}")

ue.write_text(s)

print(
    f"DELAY_PATCH_OK "
    f"gnb_offset_count={n4} "
    f"ue_offset_count={n5}"
)
PY_CFG

echo "===== EFFECTIVE DELAY PARAMETERS ====="

grep -nE \
'cellSpecificKoffset_r17|ta-Common-r17|prop_delay|^[[:space:]]*offset[[:space:]]*=' \
"$OUT/gnb_geo_harq_on.conf"

grep -nE \
'^[[:space:]]*offset[[:space:]]*=' \
"$OUT/nrue_geo.conf"


echo "===== START gNB ====="

if [[ "$SEED" == "auto" ]]; then
  sudo env OAI_FT="$OAI_FT" bash -c 'echo $$ > "$1"; shift; exec "$@"' _ "$OUT/nr-softmodem.pid" ./nr-softmodem \
    -O "$OUT/gnb_geo_harq_on.conf" \
    --rfsim \
    --rfsimulator.[0].options chanmod \
    --telnetsrv \
    > "$OUT/gnb.log" 2>&1 &
else
  sudo env OAI_FT="$OAI_FT" OAI_RNGSEED="$SEED" bash -c 'echo $$ > "$1"; shift; exec "$@"' _ "$OUT/nr-softmodem.pid" \
    ./nr-softmodem \
    -O "$OUT/gnb_geo_harq_on.conf" \
    --rfsim \
    --rfsimulator.[0].options chanmod \
    --telnetsrv \
    > "$OUT/gnb.log" 2>&1 &
fi

for i in $(seq 1 30); do
  if ss -ltn | grep -q ':9090'; then
    break
  fi
  sleep 1
done

if ! ss -ltn | grep -q ':9090'; then
  echo "OUTCOME=GNB_START_FAIL" | tee "$OUT/outcome.txt"
  exit 0
fi

echo "===== START UE ====="

sudo bash -c 'echo $$ > "$1"; shift; exec "$@"' _ "$OUT/nr-uesoftmodem.pid" ./nr-uesoftmodem \
  -O "$OUT/nrue_geo.conf" \
  --band 254 \
  -C 2488400000 \
  --CO -873500000 \
  -r 25 \
  --numerology 0 \
  --ssb 60 \
  --rfsim \
  --rfsimulator.[0].options chanmod \
  > "$OUT/ue.log" 2>&1 &

echo "===== WAIT FOR UE TUN ====="

ATTACHED=0
for i in $(seq 1 180); do
  if ip -4 addr show oaitun_ue1 >/dev/null 2>&1; then
    ATTACHED=1
    break
  fi
  sleep 1
done

if [[ "$ATTACHED" != "1" ]]; then
  echo "OUTCOME=ATTACH_FAIL" | tee "$OUT/outcome.txt"
  exit 0
fi

UEIP=$(ip -4 -o addr show oaitun_ue1 |
  awk '{print $4}' |
  cut -d/ -f1)

echo "UEIP=$UEIP"

echo "===== BASELINE PING ====="
set +e
ping -I oaitun_ue1 -c 3 "${HARQ_CORE_IP:?required}" \
  > "$OUT/baseline_ping.txt" 2>&1
BASE_PING_STATUS=$?
set -e

if [[ "$BASE_PING_STATUS" -ne 0 ]]; then
  echo "OUTCOME=BASELINE_CONNECTIVITY_FAIL" | tee "$OUT/outcome.txt"
  exit 0
fi

RNTI=""
for i in $(seq 1 30); do
  RNTI=$(
    grep 'ulsch_rounds' "$OUT/gnb.log" 2>/dev/null |
      tail -n 1 |
      sed -n 's/^UE \([0-9a-fA-F]\+\):.*/\1/p' || true
  )
  [[ -n "$RNTI" ]] && break
  sleep 1
done

if [[ -z "$RNTI" ]]; then
  echo "OUTCOME=NO_ACTIVE_RNTI" | tee "$OUT/outcome.txt"
  exit 0
fi

echo "$RNTI" > "$OUT/active_rnti.txt"
echo "ACTIVE_RNTI=$RNTI"

echo "===== APPLY TARGET NOISE $NOISE dB ====="

printf 'channelmod modify 1 noise_power_dB %s\n' "$NOISE" |
  timeout 3 nc 127.0.0.1 9090 \
  > "$OUT/channel_modify.txt" 2>&1 || true

sleep 3

printf 'channelmod show current\n' |
  timeout 3 nc 127.0.0.1 9090 \
  > "$OUT/channel_after_modify.txt" 2>&1 || true

echo "===== TARGET PING ====="
set +e
ping -I oaitun_ue1 -c 5 "${HARQ_CORE_IP:?required}" \
  > "$OUT/target_ping.txt" 2>&1
TARGET_PING_STATUS=$?
set -e

if ! ip -4 addr show oaitun_ue1 >/dev/null 2>&1; then
  echo "OUTCOME=TARGET_SESSION_COLLAPSE_BEFORE_IPERF" |
    tee "$OUT/outcome.txt"
  exit 0
fi

sleep 3

grep "^UE $RNTI: ulsch_rounds" "$OUT/gnb.log" |
  tail -n 1 > "$OUT/pre_ul_stats.txt" || true

: # Existing iperf3 server preserved
sleep 1

sudo docker exec "$EXTDN" timeout 150 iperf3 -s -1 -V -p 5202 \
  > "$OUT/server.log" 2>&1 &
SERVER_PID=$!

sleep 2

GNB_START=$(stat -c '%s' "$OUT/gnb.log")
UE_START=$(stat -c '%s' "$OUT/ue.log")

echo "===== RUN TCP $RATE ====="

set +e
python3 -c 'import time; print(time.monotonic_ns())' > "$OUT/start.ns"
timeout --signal=INT --kill-after=5s 90s \
  iperf3 \
    -c "${HARQ_CORE_IP:?required}" -p 5202 \
    -B "$UEIP" \
    -b "$RATE" \
    -l 1200 \
    -t 30 \
    -i 1 \
    --forceflush \
    -V \
    > "$OUT/client.log" 2>&1
CLIENT_STATUS=$?
python3 -c 'import time; print(time.monotonic_ns())' > "$OUT/end.ns"
set -e

echo "$CLIENT_STATUS" > "$OUT/client_exit_status.txt"

for i in $(seq 1 15); do
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then
    break
  fi
  sleep 1
done

if kill -0 "$SERVER_PID" 2>/dev/null; then
  : # Existing iperf3 server preserved
  kill "$SERVER_PID" 2>/dev/null || true
fi

GNB_END=$(stat -c '%s' "$OUT/gnb.log")
UE_END=$(stat -c '%s' "$OUT/ue.log")

grep "^UE $RNTI: ulsch_rounds" "$OUT/gnb.log" |
  tail -n 1 > "$OUT/post_ul_stats.txt" || true

dd if="$OUT/gnb.log" \
  of="$OUT/gnb_transaction.log" \
  bs=1 skip="$GNB_START" count=$((GNB_END-GNB_START)) \
  status=none || true

dd if="$OUT/ue.log" \
  of="$OUT/ue_transaction.log" \
  bs=1 skip="$UE_START" count=$((UE_END-UE_START)) \
  status=none || true

set +e
ping -I oaitun_ue1 -c 3 "${HARQ_CORE_IP:?required}" \
  > "$OUT/post_ping.txt" 2>&1
POST_PING_STATUS=$?
set -e

grep 'Initializing random number generator, seed' \
  "$OUT/gnb.log" > "$OUT/gnb_seed.txt" 2>/dev/null || true

grep 'Initializing random number generator, seed' \
  "$OUT/ue.log" > "$OUT/ue_seed.txt" 2>/dev/null || true

python3 - "$OUT" "$CLIENT_STATUS" "$TARGET_PING_STATUS" "$POST_PING_STATUS" <<'PY'
import pathlib, re, sys

p = pathlib.Path(sys.argv[1])
client_status = int(sys.argv[2])
target_ping_status = int(sys.argv[3])
post_ping_status = int(sys.argv[4])

pat = re.compile(
    r'ulsch_rounds\s+(\d+)/(\d+)/(\d+)/(\d+),\s+'
    r'ulsch_errors\s+(\d+),\s+'
    r'ulsch_DTX\s+(\d+)'
)

def read(name):
    f = p / name
    return f.read_text(errors="ignore").strip() if f.exists() else ""

pre = read("pre_ul_stats.txt")
post = read("post_ul_stats.txt")

a = pat.search(pre)
b = pat.search(post)

lines = []

if a and b:
    A = list(map(int, a.groups()))
    B = list(map(int, b.groups()))
    d = [B[i] - A[i] for i in range(6)]
    d0,d1,d2,d3,de,ddtx = d

    lines += [
        f"delta_round0={d0}",
        f"delta_round1={d1}",
        f"delta_round2={d2}",
        f"delta_round3={d3}",
        f"delta_errors={de}",
        f"delta_dtx={ddtx}",
    ]

    if d0 > 0:
        lines += [
            f"raw_first_tx_bler_pct={100*d1/d0:.6f}",
            f"round2_ratio_pct={100*d2/d0:.6f}",
            f"round3_ratio_pct={100*d3/d0:.6f}",
            f"residual_error_pct={100*de/d0:.6f}",
        ]

client = read("client.log")
server = read("server.log")

receiver_line = ""
for line in server.splitlines():
    if "receiver" in line:
        receiver_line = line.strip()

server_complete = (
    "Test Complete" in server
    and receiver_line != ""
)

client_result_received = (client_status == 0)

normal_complete = server_complete and client_result_received

if normal_complete:
    outcome = "COMPLETE"
elif server_complete and not client_result_received:
    outcome = "CLIENT_RESULT_EXCHANGE_FAILURE"
elif client_status == 124 or post_ping_status != 0:
    outcome = "SESSION_COLLAPSE_OR_TIMEOUT"
else:
    outcome = "APPLICATION_INCOMPLETE"

lines += [
    f"client_exit_status={client_status}",
    f"target_ping_status={target_ping_status}",
    f"post_ping_status={post_ping_status}",
    f"server_data_complete={'yes' if server_complete else 'no'}",
    f"client_result_received={'yes' if client_result_received else 'no'}",
    f"normal_completion={'yes' if normal_complete else 'no'}",
    f"outcome={outcome}",
]

if receiver_line:
    lines.append("server_receiver_summary=" + receiver_line)

(p / "summary.txt").write_text("\n".join(lines) + "\n")
(p / "outcome.txt").write_text("OUTCOME=" + outcome + "\n")

print("\n".join(lines))
PY

echo
echo "===== FINAL SUMMARY ====="
cat "$OUT/summary.txt"

echo
echo "RESULT_DIR=$OUT"
