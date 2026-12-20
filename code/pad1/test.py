from pathlib import Path
from tempfile import TemporaryDirectory
from account import audit
with TemporaryDirectory() as w:
 r=Path(w)/'native_test';r.mkdir()
 (r/'start.ns').write_text('1');(r/'end.ns').write_text('15')
 g='FT_GRANT ns=2 frame=10 slot=2 pid=3 rnti=8 seq=6 bytes=51\n'
 a='PAD_RX ns=18 frame=10 slot=2 pid=3 rnti=8 total=51 data=30 sig=0 ce=1 hdr=3 tag=1 body=16 left=0 unknown=0\n'
 def run(s):
  (r/'gnb.log').write_text(s);return audit(r)
 x=run(g+a)
 assert x['accepted'] and x['padding_subpdu_B']==17
 assert not run(g)['accepted']
 assert not run(g+a.replace('body=16','body=17'))['accepted']
 assert not run(g+a.replace('slot=2','slot=3'))['accepted']
 assert not run(g+a.replace('pid=3','pid=4'))['accepted']
 assert not run(g+g.replace('ns=2','ns=3')+a)['accepted']
 assert run(g+a.replace('data=30 sig=0 ce=1 hdr=3 tag=1 body=16','data=0 sig=0 ce=0 hdr=0 tag=1 body=50'))['accepted']
print('PAD_TEST_OK')
