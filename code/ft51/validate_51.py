from pathlib import Path
from collections import Counter
import sys
import re
import json
import statistics

run = Path(sys.argv[1])
arm = int(sys.argv[2])

expected = (4, 5, 51, 13, 18, 1)

def read(name):
    return (run / name).read_text(errors="replace")

def require(condition, message):
    if not condition:
        raise SystemExit("VALIDATION_FAILED: " + message)

print("=" * 65)
print("STRICT MEASUREMENT WINDOW VALIDATION")
print("RUN:", run.name)
print("HARQ:", arm)
print("=" * 65)

require(arm in (16, 32), "Invalid HARQ arm")

require(
    "OUTCOME=COMPLETE" in read("outcome.txt"),
    "Experiment incomplete"
)

cfg = read("gnb_geo_harq_on.conf")

require(
    re.search(r'num_ulharq\s*=\s*' + str(arm) + r'\s*;', cfg),
    "Incorrect HARQ process budget"
)

require(
    re.search(r'disable_harq\s*=\s*0\s*;', cfg),
    "HARQ disabled"
)

require(
    re.search(r'cellSpecificKoffset_r17\s*=\s*478\s*;', cfg),
    "Incorrect Koffset"
)

require(
    re.search(r'ta-Common-r17\s*=\s*58629666\s*;', cfg),
    "Incorrect ta-Common"
)

start = int(read("start.ns").strip())
end = int(read("end.ns").strip())

require(end > start, "Invalid time window")

rows = []
outside = Counter()
malformed = 0

with (run / "gnb.log").open(errors="replace") as f:

    for line in f:

        if "FT_GRANT ns=" not in line:
            continue

        d = {
            k: int(v)
            for k, v in re.findall(r'(\w+)=(\d+)', line)
        }

        keys = [
            "ns", "frame", "slot", "mcs",
            "rb", "bytes", "symbols", "dmrs", "layers"
        ]

        if not all(k in d for k in keys):
            malformed += 1
            continue

        profile = tuple(
            d[k] for k in
            ["mcs", "rb", "bytes", "symbols", "dmrs", "layers"]
        )

        if start <= d["ns"] <= end:
            rows.append(d)
        else:
            outside[profile] += 1

require(malformed == 0, "Malformed grant records")
require(len(rows) > 1, "Insufficient grant records")

profiles = Counter(
    tuple(
        x[k] for k in
        ["mcs", "rb", "bytes", "symbols", "dmrs", "layers"]
    )
    for x in rows
)

print("\n===== OUTSIDE MEASUREMENT WINDOW =====")

for p, n in outside.most_common(10):
    print(p, "count =", n)

print("\n===== INSIDE MEASUREMENT WINDOW =====")

for p, n in profiles.most_common(15):
    print(p, "count =", n)

matched = profiles.get(expected, 0)

mismatch = len(rows) - matched

print("Total new grants:", len(rows))
print("Matching grants:", matched)
print("Mismatching grants:", mismatch)

require(mismatch == 0, "Grant profile mismatch")

ns = [x["ns"] for x in rows]

require(
    all(b >= a for a, b in zip(ns, ns[1:])),
    "Non-monotonic timestamps"
)

slots = [
    x["frame"] * 10 + x["slot"]
    for x in rows
]

gaps = [
    (b-a) % 10240
    for a, b in zip(slots, slots[1:])
]

require(max(gaps) < 5120, "Ambiguous radio-time wrap")

radio_s = sum(gaps) / 1000
wall_s = (ns[-1] - ns[0]) / 1e9
window_s = (end - start) / 1e9

require(radio_s > 0 and wall_s > 0, "Invalid duration")

grant_rate = (len(rows)-1) / radio_s

scheduled_bytes = sum(x["bytes"] for x in rows)

print("\n===== TIMING =====")

print("Client command window s:", round(window_s, 6))
print("First-last grant wall s:", round(wall_s, 6))
print("First-last grant radio s:", round(radio_s, 6))
print("Radio/wall ratio:", round(radio_s / wall_s, 6))

print("\n===== CAPACITY =====")

print("Scheduled new-TB bytes:", scheduled_bytes)
print("New grants per radio second:", round(grant_rate, 6))
print("Mean TBS bytes:", statistics.mean(
    x["bytes"] for x in rows
))

print("Nominal PID turnover limit:",
      round(arm / 0.484, 6))

print("Observed rate / nominal limit (%):",
      round(100 * grant_rate / (arm / 0.484), 4))

summary = read("summary.txt")

receiver = None

for line in read("server.log").splitlines():

    m = re.search(
        r'([\d.]+)-\s*([\d.]+)\s+sec.*?'
        r'([\d.]+)\s+([KMG]?)bits/sec\s+receiver',
        line
    )

    if m:
        a, b, rate, unit = m.groups()

        receiver = {
            "duration_s": float(b)-float(a),
            "goodput_kbps": float(rate) *
            {"":0.001, "K":1, "M":1000, "G":1000000}[unit]
        }

require(receiver is not None, "Missing receiver measurement")

print("\n===== TCP RECEIVER =====")

print("Receiver goodput kbit/s:", receiver["goodput_kbps"])
print("Receiver duration s:", receiver["duration_s"])

result = {
    "run": run.name,
    "harq": arm,
    "mcs": 4,
    "prb": 5,
    "tbs_bytes": 51,
    "symbols": 13,
    "dmrs": 18,
    "layers": 1,
    "new_grants": len(rows),
    "mismatches": mismatch,
    "scheduled_bytes": scheduled_bytes,
    "client_window_s": window_s,
    "grant_wall_s": wall_s,
    "grant_radio_s": radio_s,
    "radio_wall_ratio": radio_s / wall_s,
    "grants_per_radio_s": grant_rate,
    **receiver
}

for key in [
    "delta_round0", "delta_round1",
    "delta_round2", "delta_round3",
    "delta_errors", "delta_dtx"
]:
    m = re.search(rf'(?m)^{key}=(\d+)', summary)

    if m:
        result[key] = int(m.group(1))
        print(key, "=", m.group(1))

(run / "validated_51.json").write_text(
    json.dumps(result, indent=2)
)

print("\nSTRICT_WINDOW_VALIDATION_PASS")
