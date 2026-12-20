from pathlib import Path
from collections import Counter
import re
import sys
import json

r = Path(sys.argv[1])
condition = sys.argv[2]

server = (r / "server.log").read_text(errors="replace")

pattern = re.compile(
    r'\]\s+([\d.]+)-([\d.]+)\s+sec\s+'
    r'([\d.]+)\s+(\w+).*?'
    r'\s([\d.]+)\s+([KMG]?)bits/sec'
)

intervals = []

for line in server.splitlines():

    if "receiver" in line or "sender" in line:
        continue

    m = pattern.search(line)

    if not m:
        continue

    a, b, amount, unit, rate, scale = m.groups()

    a = float(a)
    b = float(b)

    if a >= 30:
        continue

    value = float(rate) * {
        "": 0.001,
        "K": 1,
        "M": 1000,
        "G": 1000000
    }[scale]

    intervals.append((a,b,value))


from decimal import Decimal

if not intervals:
    raise SystemExit("NO_INTERVAL_DATA")

previous = Decimal("0")
weighted = Decimal("0")

for a,b,rate in intervals:

    a = Decimal(str(a))
    b = Decimal(str(b))
    rate = Decimal(str(rate))

    if a != previous:
        raise SystemExit(
            f"WINDOW_GAP_OR_OVERLAP: {previous} to {a}"
        )

    if b <= a or b > 30:
        raise SystemExit(
            f"INVALID_WINDOW_BOUNDARY: {a}-{b}"
        )

    weighted += rate*(b-a)

    previous = b

if previous != Decimal("30"):
    raise SystemExit(
        f"EXACT_30S_WINDOW_UNAVAILABLE: {previous}"
    )

goodput = float(weighted/Decimal("30"))

start = int((r/"start.ns").read_text())
end = int((r/"end.ns").read_text())

rows = []

with (r/"gnb.log").open(errors="replace") as f:

    for line in f:

        if "FT_GRANT ns=" not in line:
            continue

        d = {
            k:int(v)
            for k,v in re.findall(r'(\w+)=(\d+)',line)
        }

        if start <= d["ns"] <= end:
            rows.append(d)

if len(rows) < 2:
    raise SystemExit("INSUFFICIENT_TRACE")

slots = [x["frame"]*10+x["slot"] for x in rows]

gaps = [
    (b-a)%10240
    for a,b in zip(slots,slots[1:])
]

if max(gaps) >= 5120:
    raise SystemExit("RADIO_TIME_REVIEW_REQUIRED")

radio = sum(gaps)/1000

wall = (rows[-1]["ns"]-rows[0]["ns"])/1e9

profiles = Counter(
    (x["mcs"],x["rb"],x["bytes"],
     x["symbols"],x["dmrs"],x["layers"])
    for x in rows
)

if condition.startswith("F"):

    if set(profiles) != {(4,5,51,13,18,1)}:
        raise SystemExit("FIXED_PROFILE_MISMATCH")

result = {
    "condition": condition,
    "receiver_30s_kbps": round(goodput,6),
    "grant_count": len(rows),
    "grant_radio_s": radio,
    "grant_wall_s": wall,
    "radio_wall_ratio": radio/wall,
    "grant_rate_radio": (len(rows)-1)/radio,
    "scheduled_bytes": sum(x["bytes"] for x in rows),
    "mean_tbs": sum(
        x["bytes"] for x in rows
    )/len(rows),
    "client_window_s": (end-start)/1e9,
    "number_of_profiles": len(profiles)
}

summary = (r/"summary.txt").read_text(errors="replace")

for key in [
    "delta_round0",
    "delta_round1",
    "delta_round2",
    "delta_round3",
    "delta_errors",
    "delta_dtx"
]:

    m = re.search(rf'(?m)^{key}=(\d+)',summary)

    if m:
        result[key] = int(m.group(1))

for line in server.splitlines():

    if "receiver" not in line:
        continue

    m = pattern.search(line)

    if m:

        a,b,amount,unit,rate,scale = m.groups()

        result["full_receiver_s"] = float(b)-float(a)

        result["full_receiver_kbps"] = float(rate)*{
            "":0.001,
            "K":1,
            "M":1000,
            "G":1000000
        }[scale]

(r/"window_metrics.json").write_text(
    json.dumps(result,indent=2)
)

for key,value in result.items():
    print(f"{key}={value}")

print("WINDOW_METRICS_OK")
