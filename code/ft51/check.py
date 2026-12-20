import sys,re,collections,json
from pathlib import Path
r=Path(sys.argv[1])
mode=sys.argv[2]
def read(n):return (r/n).read_text(errors='replace')
def require(x,msg):
 if not x:raise SystemExit(msg)
require(re.search(r'num_ulharq\s*=\s*'+sys.argv[3]+r'\s*;',read('gnb_geo_harq_on.conf')),'PID config mismatch')
require(re.search(r'model 1\b(?:(?!model \d).)*noise:\s*-6\.250+\s+rchannel offset:\s*1833524',read('channel_after_modify.txt'),re.S),'Check model 1 noise and delay')
a,b=[int(read(n+'.ns')) for n in ['start','end']]
rows=[]
with (r/'gnb.log').open(errors='replace') as f:
 for line in f:
  if 'FT_GRANT ns=' in line:
   d={k:int(v) for k,v in re.findall(r'(\w+)=(\d+)',line)}
   if a<=d['ns']<=b: rows.append(d)
require(len(rows)>1,'Missing grant trace')
c=collections.Counter(tuple(x[k] for k in ['mcs','rb','bytes','symbols','dmrs','layers']) for x in rows)
print('MCS PRB TBS_B symbols DMRS_RE layers : count',c.most_common(8))
slots=[x['frame']*10+x['slot'] for x in rows]
gaps=[(y-x)%10240 for x,y in zip(slots,slots[1:])]
require(max(gaps)<5120,'Ambiguous SFN wrap')
wall=(rows[-1]['ns']-rows[0]['ns'])/1e9
print('Grants',len(rows),'first-last wall s',round(wall,4),'radio s',sum(gaps)/1000,'ratio',round(sum(gaps)/1000/wall,4))
print('Receiver', [l for l in read('server.log').splitlines() if 'receiver' in l][-1])
if mode!='native':
 m,p,t=map(int,mode.split(','))
 require(len(c)==1,'Multiple grant profiles')
 x=next(iter(c))
 require(x[:2]==(m,p) and t in (0,x[2]),'Grant mismatch')
 print('STRICT_MODE='+str(m)+','+str(p)+','+str(x[2]))
(r/'ft_profile.json').write_text(json.dumps(c.most_common()))
print('TRACE_CHECK_OK')
