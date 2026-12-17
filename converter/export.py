"""Emotes out of Fortnite: export.py EID_x ...  or @file with one id per line -> work/emote_src. Skips the ones that are already there."""
import sys,os,concurrent.futures as cf,subprocess,config
X=config.EXPORTER; OUT=config.SRC
def have():
    r={}
    for d in os.listdir(OUT):
        f=os.path.join(OUT,d,'export_info.txt')
        if os.path.exists(f) and any(x.endswith('.psa') for x in os.listdir(os.path.join(OUT,d))): r[open(f,encoding='utf-8').read().split(' ')[0].lower()]=d
    return r
if __name__=='__main__':
    E=[]
    for a in sys.argv[1:]: E+=open(a[1:]).read().split() if a[0]=='@' else [a]
    h=have(); print('already exported:',[(e,h[e.lower()]) for e in E if e.lower() in h]); E=[e for e in E if e.lower() not in h]; print(len(E),'to export',flush=True)
    def one(e):
        r=subprocess.run([X,'export',e,'--out',OUT],capture_output=True,text=True,encoding='utf-8',errors='replace'); o=r.stdout+r.stderr
        return e,[l for l in o.splitlines() if ('WARNING' in l or 'done:' in l or 'xception' in l or 'FAILED' in l)][-4:]
    with cf.ThreadPoolExecutor(3) as p:
        for k,(e,l) in enumerate(p.map(one,E)): print(k+1,e,[x[:170] for x in l],flush=True)
    h=have(); print('MISSING',[e for e in E if e.lower() not in h])
