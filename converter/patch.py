"""data/patchlist.json -> a patched copy of anim.rpf: patch.py [--check] | --install | --uninstall
The copy is always made from the untouched archive (anim.rpf.orig once the mod is installed), every table in it stays byte-identical."""
import json,subprocess,sys,os,zlib,config
ORG=config.original(); new=config.NEWRPF
if '--install' in sys.argv or '--uninstall' in sys.argv:
    if config.running(): sys.exit('Close GTA VI first.')
    if '--uninstall' in sys.argv:
        if not os.path.exists(config.ORIG): sys.exit('Nothing to undo: there is no anim.rpf.orig.')
        os.replace(config.ORIG,config.ANIM); print('The original anim.rpf is back.'); sys.exit()
    if not os.path.exists(new): sys.exit('Run patch.py first.')
    assert os.path.getsize(new)==os.path.getsize(ORG)
    if not os.path.exists(config.ORIG): os.rename(config.ANIM,config.ORIG)      # the untouched archive is kept
    os.replace(new,config.ANIM); print('Dances installed. The untouched archive is anim.rpf.orig.'); sys.exit()
P=json.load(open(config.data('patchlist.json'))); S={s['name']:s for s in json.load(open(config.data('slots.json')))}; assert len({v['dict'] for v in P.values()})==len(P)
def run(*c):
    r=subprocess.run([config.OPENRAGE,'rpf9',*c,'--exe',config.EXE],capture_output=True,text=True,encoding='utf-8',errors='replace'); return r.returncode,[l for l in (r.stdout+r.stderr).splitlines() if ' INFO ' not in l]
def args(ids): return [x for k in ids for x in ('--entry',P[k]['entry'],'--with',config.data(P[k]['body']))]
ids=list(P); ok=[]; bad=[]
def fits(ids):
    c,t=run('fits',ORG,*args(ids))
    if c==0: ok.extend(ids); return
    if len(ids)==1: bad.append(ids[0]); print('DOES NOT FIT',ids[0],[l[:160] for l in t][-3:]); return
    h=len(ids)//2; fits(ids[:h]); fits(ids[h:])
for i in range(0,len(ids),43): fits(ids[i:i+43])
print('fit',len(ok),'bad',bad,flush=True)
if bad or '--check' in sys.argv: sys.exit(1 if bad else 0)
if os.path.exists(new): os.remove(new)
c,t=run('patch',ORG,*args(ids),'--out',new,'--quiet'); print('patch',c,t[-1][:200] if t else '',flush=True)
if c: sys.exit(1)
c,t=run('verify-patch',ORG,new); print('verify',c,t[-1][:260],flush=True)
n=0
with open(new,'rb') as f:
    for k,v in P.items():
        r=b''
        for o,cs,u in S[v['dict']]['streams']: f.seek(o); r+=zlib.decompressobj().decompress(f.read(cs))
        n+= r==open(config.data(v['body']),'rb').read()
print('read back identical',n,'of',len(P))
