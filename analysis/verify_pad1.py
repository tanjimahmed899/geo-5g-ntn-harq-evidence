#!/usr/bin/env python3
"""Check four processed PAD1 pilots for byte conservation."""
from pathlib import Path
import json
ROOT=Path(__file__).resolve().parent.parent
p=ROOT/'evidence/pad1'
for arm in ('N16','N32','F16','F32'):
    d=json.loads((p/f'{arm}_pilot_metrics.json').read_text())
    assert d['condition']==arm and d['accepted'] and d['seq_ok'] and d['profile_ok']
    assert d['grants']==d['matched']
    total=sum(int(d[k]) for k in ('data_B','sig_B','ce_B','hdr_B','padding_subpdu_B'))
    assert total==d['scheduled_B']==d['bytes_B'],(arm,total)
    pct=100*d['padding_subpdu_B']/d['scheduled_B']
    print(f'{arm}: matched grants {d["grants"]}, {d["scheduled_B"]} total bytes, padding {pct:.2f}%')
