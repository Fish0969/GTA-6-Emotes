"""Exported emotes -> work/emotes/<id>/{info.txt, icon.png, intro.wav, loop.wav}: add.py EID_x ... | @file
Picks the intro and loop music, mixes sounds that Fortnite's montage fires at set times, works out the walking speed."""
import sys,os,re,json,wave,shutil
import numpy as np, config, segs; from psa import fk; from export import have,OUT
NEW=config.NEW
CLAP=OUT+r'\Boogie Bomb\dance_soldier_clap.wav'
# sounds that Fortnite's montage fires at set times (s, volume); the list replaces the normal music pick
SFX={'EID_DeepDab':[('SFX_Emote_DeepDab_Dab_01',.08,1),('SFX_Emote_DeepDab_Cloth_02',.32,1),('SFX_Emote_DeepDab_Cloth_03',1.29,1),('SFX_Emote_DeepDab_FootOut',1.42,1)],
     'EID_Dab':[(OUT+r'\Deep Dab\SFX_Emote_DeepDab_Dab_01.wav',0,1)],       # Dab itself has no sound in the files
     'EID_FastCheetah':[('IP_Emote_FastCheetah_Laugh_01',1.2,1),('IP_Emote_FastCheetah_FinalLaugh_01',6.37,1)],
     'EID_IHeartYou':[],'EID_Chicken':[('athena_emote_chicken_foley_01',0,1)]+[(CLAP,t,.5) for t in (.27,.78,1.26,1.72,2.15,2.63,3.03,3.54)]}
FIT={'EID_Chicken','EID_ParallelComic'}          # sound bed cut / padded to the dance's loop length (else it drifts away)
def rd(p):
    w=wave.open(p); assert w.getsampwidth()==2,p; x=np.frombuffer(w.readframes(w.getnframes()),'<i2').reshape(-1,w.getnchannels()).astype(float); return x,w.getframerate()
def to(x,r,ch,fr):
    if x.shape[1]==1 and ch==2: x=np.repeat(x,2,1)
    if x.shape[1]==2 and ch==1: x=x.mean(1,keepdims=True)
    if r!=fr: n=int(len(x)*fr/r); t=np.arange(n)*r/fr; x=np.stack([np.interp(t,np.arange(len(x)),x[:,c]) for c in range(ch)],1)
    return x
def wr(p,x,r):
    K=24576.; a=np.abs(x); x=np.where(a>K,np.sign(x)*(K+(32767-K)*np.tanh((a-K)/(32767-K))),x)
    w=wave.open(p,'wb'); w.setnchannels(x.shape[1]); w.setsampwidth(2); w.setframerate(r); w.writeframes(np.round(x).astype('<i2').tobytes()); w.close()
def mix(items,dur,wrap=False):
    r=48000; o=np.zeros((int(dur*r),2))
    for p,t,v in items:
        x=to(*rd(p),2,r)*v; s=int(t*r)
        if wrap: np.add.at(o,(s+np.arange(len(x)))%len(o),x)
        else: m=min(len(x),len(o)-s); o[s:s+m]+=x[:m]
    return o,r
def walk(T,scale):
    """planted foot's backward speed and the pelvis drift of a walking clip (m/s, Fortnite y = forward)"""
    ix={n:i for i,n in enumerate(T['names'])}; _,P=fk(T['par'],[T['rot'][:,i] for i in range(len(ix))],[T['pos'][:,i] for i in range(len(ix))])
    L,R_,H=P[ix['foot_l']],P[ix['foot_r']],P[ix['pelvis']]; v=[]
    for f in range(1,len(L)):
        if abs(L[f,2]-R_[f,2])>.02: q=L if L[f,2]<R_[f,2] else R_; v.append((q[f]-q[f-1])[:2]*30)
    return np.median(v,0)*scale if len(v)>10 else np.zeros(2),(H[-1]-H[0])[:2]/((len(H)-1)/30)*scale
E=[]
for a in sys.argv[1:]: E+=open(a[1:]).read().split() if a[0]=='@' else [a]
h=have(); n=1+max([int(config.info(x).get('slot',0)) for x in os.listdir(NEW)] or [-1])
for eid in E:
    f=h.get(eid.lower())
    if not f: print('not exported:',eid); continue
    d=os.path.join(OUT,f); info=open(d+r'\export_info.txt',encoding='utf-8').read(); name=re.search(r'= "(.*)" \(',info).group(1); i=re.sub('[^a-z0-9]','',name.lower()); o=f'{NEW}\\{i}'
    new=not os.path.isdir(o); os.makedirs(o,exist_ok=True); slot=n if new else int(re.search(r'slot=(\d+)',open(o+r'\info.txt',encoding='utf-8').read()).group(1)); n+=new
    s=segs.load(d); lf,loops=s['loopFrame'],s['loops']; ims=(lf if loops else s['n']-1)/30*1000; L=(s['n']-1-lf)/30; out=[f'slot={slot}',f'eid={eid}',f'folder={f}',f'name={name}',f'introMs={round(ims)}',f'loops={int(loops)}']; note=''
    mv=s['moving']
    if loops and (s['move'] or mv.get('moving')=='1'):
        sp=float(mv.get('speed') or 0)/100*1.066; foot,drift=walk(s['move'] or s['main'],1.066)
        if sp<=0: sp=float(np.hypot(*foot)) if np.hypot(*foot)>=.5 else 1.0
        out+=['move=move' if s['move'] else 'move=loop',f'moveSpeed={sp:.3f}']; note+=f' walk {sp:.2f} m/s (planted foot {foot.round(2)}, drift {drift.round(2)})'
    open(o+r'\info.txt','w',encoding='utf-8').write('\n'.join(out)+'\n')
    shutil.copy(next(os.path.join(d,x) for x in os.listdir(d) if x.lower().endswith('.png')),o+r'\icon.png')
    for k in('intro','loop'):
        if os.path.exists(f'{o}\\{k}.wav'): os.remove(f'{o}\\{k}.wav')
    W=[os.path.join(d,x) for x in os.listdir(d) if x.lower().endswith('.wav')]; g=lambda r,x:re.search(r,os.path.basename(x),re.I)
    if eid in SFX and SFX[eid]:
        it=[(p if ':' in p else os.path.join(d,p+'.wav'),t,v) for p,t,v in SFX[eid]]; it=[x for x in it if os.path.exists(x[0])]   # (the clap comes out of Boogie Bomb)
        if loops: x,r=mix(it,L,True); wr(o+r'\loop.wav',x,r)
        else: x,r=mix(it,max(s['n']/30,max(t+len(rd(p)[0])/rd(p)[1] for p,t,v in it))); wr(o+r'\intro.wav',x,r)
        mus='effects at their times'
    else:
        wi=next((w for w in W if g('intro|_start',w)),None); wl=next((w for w in W if g('loop|_lp',w)),None); rest=[w for w in W if w not in(wi,wl)]
        if not wl and rest: wl=max(rest,key=os.path.getsize)
        if not loops: a,b=wi or wl,None
        elif ims<=0: a,b=None,wl or wi
        else: a,b=wi,wl
        if a and b and loops:                                    # 1 intro file that covers the dance's intro exactly, the loop music starts with the loop section
            x,r=rd(a); y,r2=rd(b); y=to(y,r2,2,48000); x=to(x,r,2,48000); st=int(round(ims*48)); 
            if len(x)>st+4800: m=np.zeros((max(len(x),st+len(y)),2)); m[:len(x)]=x; m[st:st+len(y)]+=y; wr(o+r'\intro.wav',m,48000); note+=' premixed'
            else: wr(o+r'\intro.wav',np.pad(x,((0,max(0,st-len(x))),(0,0))),48000)
        elif a: shutil.copy(a,o+r'\intro.wav')
        elif b and loops and ims>0:                              # no intro music: silence until the loop? Fortnite starts the one track at 0
            pass
        if b:
            if eid in FIT: x,r=rd(b); m=int(round(L*r)); x=x[:m] if len(x)>=m else np.pad(x,((0,m-len(x)),(0,0))); wr(o+r'\loop.wav',x,r)
            else: shutil.copy(b,o+r'\loop.wav')
        mus=f'{os.path.basename(a) if a else "-"} / {os.path.basename(b) if b else "-"}'
    ln={k:len(rd(f'{o}\\{k}.wav')[0])/rd(f'{o}\\{k}.wav')[1] for k in('intro','loop') if os.path.exists(f'{o}\\{k}.wav')}
    q=ln['loop']/L if loops and 'loop' in ln else 0
    if q and abs(q-round(q))*L>.04 and abs(1/q-round(1/q))*ln['loop']>.04: note+=f' !! music {ln["loop"]:.3f} s vs dance {L:.3f} s'
    pr=os.path.join(d,'Props'); print(f"{i:22} intro {ims/1000:5.2f} loop {L:6.2f} x{q:.3f} | {mus} {({k:round(v,2) for k,v in ln.items()})}{note}{' PROP' if os.path.isdir(pr) else ''}")
print(len(os.listdir(NEW)),'emotes in',NEW)
