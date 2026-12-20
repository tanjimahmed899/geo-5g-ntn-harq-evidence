import re,sys,csv,json,collections
from pathlib import Path
def audit(r):
 start,end=[int((r/(n+'.ns')).read_text()) for n in ['start','end']]
 events=[]
 for line in (r/'gnb.log').open(errors='replace'):
  kind='FT_GRANT' if 'FT_GRANT ns=' in line else 'PAD_RX' if 'PAD_RX ns=' in line else None
  if not kind: continue
  x={k:int(v) for k,v in re.findall(r'(\w+)=(-?\d+)',line.split(kind)[-1])}
  events.append((x['ns'],kind,x))
 pending={}; records=[]; unique=set(); seq=[]
 for ns,kind,x in sorted(events,key=lambda t:t[0]):
  key=x['rnti'],x['pid']
  if kind=='FT_GRANT':
   pending.pop(key,None)
   if not start<=ns<=end:continue
   unique.add(x['rnti']);seq.append(x['seq'])
   rec=dict(x,status='unmatched')
   records.append(rec);pending[key]=rec
  elif key in pending:
   g=pending.pop(key)
   g.update({'rx_ns':ns,'rx_frame':x['frame'],'rx_slot':x['slot']})
   parts=['data','sig','ce','hdr','tag','body']
   g.update({k:x[k] for k in parts})
   if g['bytes']!=x['total'] or x['left'] or x['unknown'] or sum(x[k] for k in parts)!=x['total']:
    g['status']='invalid'
   elif (x['frame'],x['slot'])!=(g['frame'],g['slot']):g['status']='timing_review'
   else:g['status']='matched'
 if not records: raise ValueError('No timestamped grants')
 with (r/'pad_rows.csv').open('w',newline='') as f:
  w=csv.DictWriter(f,fieldnames=list(dict.fromkeys(k for x in records for k in x)))
  w.writeheader();w.writerows(records)
 valid=[x for x in records if x['status']=='matched']
 result=dict(run=r.name,grants=len(records),scheduled_B=sum(x['bytes'] for x in records),status=dict(collections.Counter(x['status'] for x in records)),matched=len(valid))
 for k in ['bytes','data','sig','ce','hdr','tag','body']:
  result[k+'_B']=sum(x[k] for x in valid)
 result['padding_subpdu_B']=result['body_B']+result['tag_B']
 for k in ['body','padding_subpdu','data']:
  result[k+'_pct']=round(100*result[k+'_B']/result['bytes_B'],4) if valid else None
 result['seq_ok']=seq==list(range(seq[0],seq[0]+len(seq)))
 result['profile_ok']=r.name.startswith('native_') or all(tuple(x[k] for k in ['mcs','rb','bytes','symbols','dmrs','layers'])==(4,5,51,13,18,1) for x in records)
 result['accepted']=len(unique)==1 and result['profile_ok'] and result['seq_ok'] and len(valid)==len(records)
 (r/'pad.json').write_text(json.dumps(result,indent=2))
 return result
if __name__=='__main__':
 x=audit(Path(sys.argv[1]));print(json.dumps(x,indent=2))
 if not x['accepted']:sys.exit('PAD_REVIEW: inspect pad_rows.csv. Do not retry or impute missing bytes.')
 print('PAD_BALANCE_OK')
