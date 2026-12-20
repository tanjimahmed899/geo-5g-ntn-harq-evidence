#!/usr/bin/env python3
"""Recompute FT51 descriptive and paired statistics from the staged processed results."""
from pathlib import Path
import csv, json, math, statistics, collections
ROOT = Path(__file__).resolve().parent.parent
CSV = ROOT / 'evidence/ft51/combined_results.csv'
PLAN = ROOT / 'evidence/ft51/execution_plan.csv'
with CSV.open(newline='', encoding='utf-8') as f: data = list(csv.DictReader(f))
with PLAN.open(newline='', encoding='utf-8') as f: plan = list(csv.DictReader(f))
assert len(data)==40 and len(plan)==40
pmap={r['run_id']:r for r in plan}
assert len(pmap)==40
arms=collections.defaultdict(list)
blocks=collections.defaultdict(dict)
for row in data:
    name=row['run_id']; assert name in pmap
    spec=pmap[name]
    assert spec['condition']==row['condition'] and spec['pair']==row['pair']
    rfile=ROOT / 'evidence/ft51/runs' / (name+'.json')
    record=json.loads(rfile.read_text(encoding='utf-8'))
    assert record['condition']==row['condition']
    for key in ('receiver_30s_kbps','grant_count','mean_tbs','radio_wall_ratio'):
        assert math.isclose(float(row[key]), float(record[key]), rel_tol=1e-8, abs_tol=1e-7), (name,key)
    v=float(row['receiver_30s_kbps']); arms[row['condition']].append(v)
    pair=int(row['pair']); assert row['condition'] not in blocks[pair]
    blocks[pair][row['condition']]=v
    if row['condition'].startswith('F'):
        assert math.isclose(float(row['mean_tbs']),51.0,abs_tol=1e-9)
assert set(arms)=={'N16','N32','F16','F32'}
assert all(len(arms[k])==10 for k in arms)
assert len(blocks)==10 and all(len(b)==4 for b in blocks.values())
print('40 processed FT51 runs agree with run JSON, combined CSV, and execution plan')
for arm in ('N16','N32','F16','F32'):
    print(f'{arm}: mean={statistics.mean(arms[arm]):.6f} kbit/s, sample SD={statistics.stdev(arms[arm]):.6f} kbit/s')
tcrit=2.2621571627409915  # two-sided t(9) 97.5% quantile
for lo,hi in (('N16','N32'),('F16','F32')):
    diffs=[blocks[i][hi]-blocks[i][lo] for i in sorted(blocks)]
    mean=statistics.mean(diffs); sd=statistics.stdev(diffs); half=tcrit*sd/math.sqrt(10)
    print(f'{hi}-{lo}: paired mean difference={mean:.6f} kbit/s, 95% CI [{mean-half:.6f}, {mean+half:.6f}]')
