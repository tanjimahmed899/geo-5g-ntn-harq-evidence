from pathlib import Path
import zipfile,re,datetime
p=Path.home()/'harq_research'
d=p/'runs/pad1'
dst=p/'analysis'/('PAD1_'+datetime.datetime.now().strftime('%Y%m%d_%H%M%S')+'.zip')
with zipfile.ZipFile(dst,'x',zipfile.ZIP_DEFLATED) as z:
 for f in d.glob('*'):
  if f.is_file() and f.suffix in ('.log','.pass'):z.write(f,f.name)
  if not f.is_dir():continue
  for name in 'start.ns end.ns summary.txt outcome.txt client.log server.log pad.json pad_rows.csv channel_after_modify.txt pre_ul_stats.txt post_ul_stats.txt'.split():
   if (f/name).is_file():z.write(f/name,f.name+'/'+name)
  if (f/'gnb.log').exists():
   with z.open(f.name+'/trace.txt','w') as out:
    for l in (f/'gnb.log').open('rb'):
     if any(k in l for k in [b'FT_GRANT ns=',b'PAD_RX ns=',b'HARQ_HOLD_EVENT',b'HARQ_BLOCK_SUM']):out.write(l)
 for log in (p/"backup").glob("ft.*/build.log"):
  if log.stat().st_mtime>datetime.datetime.now().timestamp()-7200:z.writestr("build/"+log.parent.name+".txt",log.read_bytes()[-8000:])
 for f in Path(__file__).resolve().parent.glob('*'):
  if f.is_file(): z.write(f,'kit/'+f.name)
with zipfile.ZipFile(dst) as z:assert z.testzip() is None
print(dst)
