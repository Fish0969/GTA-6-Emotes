"""Emotes -> dance files. One packed timeline per emote (intro + loop, then the walking loop), cut into clips by start / end window as the game
does it, written into a dance dictionary of the game without changing its size. Writes data/bodies/*.bin + data/patchlist.json
pack.py            all emotes        pack.py --redo id id   only these, the others stay as they are"""
import sys,json,os,math,time,multiprocessing as mp,concurrent.futures as cf
import numpy as np, segs, config
from encode import *; import cliptags; from retarget import run; from slots import body; from view import pose
HZ=(30,15,10)
def source(i):
    s=segs.load(os.path.join(config.SRC,config.info(i)['folder'])); t=config.info(i); A=dict(s['main'],rate=30.0); R=run(A); n=R['n']; lf=s['loopFrame']; sec={}; tr=R['tracks']
    pad=lambda v,m:np.concatenate([v,np.repeat(v[-1:],m,0)])
    up=lambda n:-(-(n-1)//6)*6+1
    if s['loops']:
        if lf>0: sec['intro']=(0,lf/30)
        sec['loop']=(lf/30,(n-1)/30)
    else: sec['once']=(0,(n-1)/30)
    N=up(n); mover=np.tile([0,0,1.],(N,1)); tr={k:pad(v,N-n) for k,v in tr.items()}
    if t.get('move') and not s['move']:                          # no walking animation of its own (TV Off, Go Cat Go ...): Fortnite slides the dance itself along
        l=s['main']; s['move']=dict(l,rot=l['rot'][lf:],pos=l['pos'][lf:],n=l['n']-lf)
    if s['move'] and t.get('move'):
        Q=run(dict(s['move'],rate=30.0)); m=Q['n']; M=up(m); st=N-1+6; sp=float(t['moveSpeed'])   # 6 spare frames: no layer blends across
        for k in tr: tr[k]=np.concatenate([pad(tr[k],5),pad(Q['tracks'][k],M-m)])
        mv=np.zeros((M,3)); mv[:,1]=sp*np.minimum(np.arange(M),m-1)/30; mv[:,2]=1; mover=np.concatenate([pad(mover,5),mv]); sec['move']=(st/30,(st+m-1)/30)
    R['tracks']=tr; R['n']=len(mover); R['rate']=30.0; R['mover']=mover
    for k,v in tr.items():                                      # one sign per section, not across the cut
        assert len(v)==len(mover),(i,k)
    return R,sec,dict(n=n,lf=lf,seam=s['seam'],closed=s['closed'])
def cut(R,sec):
    """only the frames that the sections need, frame count 6k + 1 again"""
    a=round(min(s for s,e in sec.values())*30); z=round(max(e for s,e in sec.values())*30)+1; p=-(z-a-1)%6
    c=lambda v:np.concatenate([v[a:z],np.repeat(v[z-1:z],p,0)])
    Q=dict(R,tracks={k:c(v) for k,v in R['tracks'].items()},mover=c(R['mover'])); Q['n']=len(Q['mover']); return Q,{k:(s-a/30,e-a/30) for k,(s,e) in sec.items()}
def tracks(R,a,hz,n):
    names={joaat(x):x for x in R['skel'][0]}; T=[]
    for (bone,kind),(ty,v) in a['tracks'].items():
        k=(names.get(bone),'rotation' if kind==ROT else 'translation' if kind==TRA else None)
        x=R['tracks'].get(k)
        if x is None and (bone,kind)==(0,MT): x=R['mover']
        if x is not None:
            st=30//hz; x=x[::st]; assert len(x)==n,(len(x),n,hz); x=np.pad(x,((0,0),(0,4-x.shape[1])))
        elif (bone,kind)==(0,MR): x=np.tile([0,0,0,1.],(n,1))
        else: x=np.tile(v[0],(n,1))
        T.append((ty,x))
    return T
def mvix(a):
    k=list(a['tracks']); return (k.index((0,MT)),k.index((0,MR))) if (0,MT) in k else None
def pick(D):
    """clips that share one full animation triple -> (anim ids, clip names); none of the three used by any other clip"""
    best=None
    for c in D['clips']:
        g=tuple(sorted(w[0] for w in c['win'])); same=[x for x in D['clips'] if tuple(sorted(w[0] for w in x['win']))==g]
        if len(set(g))!=3 or any(set(w[0] for w in x['win'])&set(g) for x in D['clips'] if x not in same): continue
        hz={i:round((D['anims'][i]['frames']-1)/D['anims'][i]['duration']) for i in g}
        if sorted(hz.values())!=[10,15,30]: continue
        if best is None or len(same)>len(best[1]): best=(hz,[x['name'] for x in same])
    return best
def slot(s):
    """a slot's body and what build() needs of it (reading it is slow, so once per slot)"""
    with open(config.original(),'rb') as f: raw=body(s,f)
    D=parse(raw)
    for a in D['anims']: a['tracks']={k:(t,v[:1].copy()) for k,(t,v) in a['tracks'].items()}
    return s['name'],raw,D
def build(R,sec,raw,D,rt,tt,slow=False):
    """slow: 15 / 10 / 5 frames a second instead of 30 / 15 / 10, about half the size"""
    P=pick(D); b=bytearray(raw)
    if not P or len(P[1])<len(sec): return None,0,0,None
    hz,names=P; free=[];todo=[]
    for i,h in hz.items():
        a=D['anims'][i]; o=a['off']; h={30:15,15:10,10:5}[h] if slow else h; arr=ptr(raw,o+0x50); z0=None
        for k in range(U16(raw,o+0x58)):
            z=ptr(raw,arr+8*k); sz=U32(raw,z+4)+0x20; free.append([z,z+sz]); b[z:z+sz]=bytes(sz); z0=(z,sz) if z0 is None else z0
        n=(R['n']-1)//(30//h)+1; nb=block_bytes(raw[z0[0]:z0[0]+z0[1]],tracks(R,a,h,n),n,tt,rt,mvix(a)); todo.append((len(nb),o,nb))
        struct.pack_into('<HH',b,o+0x24,n,-(-n//16)*16-1); struct.pack_into('<f',b,o+0x28,(n-1)/h); struct.pack_into('<I',b,o+0x48,len(nb)); struct.pack_into('<H',b,o+0x58,1)
    free.sort(); m=[]
    for z,e in free:
        if m and z-m[-1][1]<16: m[-1][1]=e
        else: m.append([z,e])
    need=sum(t[0] for t in todo); have=sum(e-z for z,e in m)
    for sz,o,nb in sorted(todo,key=lambda t:-t[0]):
        c=[f for f in m if f[1]-f[0]>=sz]
        if not c: return None,need,have,None
        f=min(c,key=lambda f:f[1]-f[0]); at=f[0]; f[0]=(at+sz+15)&~15; assert not any(b[at:at+sz])
        b[at:at+sz]=nb; struct.pack_into('<Q',b,ptr(raw,o+0x50),0x50000000|at)
    use=dict(zip(names,sec)); main='loop' if 'loop' in sec else 'once' if 'once' in sec else next(iter(sec))
    for h,co in walk(raw,ptr(raw,0x48),U16(raw,0x50)):
        nm=st(raw,co+0x28)
        if nm not in names: continue
        s,e=sec[use.get(nm,main)]; struct.pack_into('<f',b,co+0x78,e-s); H=ptr(raw,co+0x68)
        for p in range(U16(raw,co+0x70)):
            struct.pack_into('<f',b,H+0x18*p+0x10,e-s); w=ptr(raw,H+0x18*p)
            for i in range(U16(raw,H+0x18*p+8)):
                struct.pack_into('<3f',b,w+0x38*i+0x28,s,e,1.0)
                struct.pack_into('<3Q',b,w+0x38*i+0x10,0,0,0)   # vanilla time curve (remap) off
    for h,co in walk(raw,ptr(raw,0x48),U16(raw,0x50)):
        if st(raw,co+0x28) in names: cliptags.clean(b,co)          # vanilla 'constraint' tags pin the hands / arms to the old pose
    return bytes(b),need,have,{v:k.replace('pack:/','').replace('.clip','') for k,v in use.items()}
def sampleclip(D,name,skel,ts):
    nm={joaat(n):n for n in skel[0]}; tr={}; c=next(x for x in D['clips'] if x['name']=='pack:/'+name+'.clip'); mv=None
    for i,s,e,r in c['win']:
        a=D['anims'][i]; hz=(a['frames']-1)/a['duration']; x=np.clip((s+ts*r)*hz,0,a['frames']-1); k=np.minimum(x.astype(int),a['frames']-2); f=(x-k)[:,None]
        for (b,T),(ty,v) in a['tracks'].items():
            if (b,T)==(0,MT): mv=v[k,:3]*(1-f)+v[k+1,:3]*f
            if b in nm and T in (ROT,TRA):
                w=v[:,:4 if T==ROT else 3]; p,q=w[k],w[k+1].copy()
                if T==ROT: q[(p*q).sum(1)<0]*=-1
                y=p*(1-f)+q*f; tr[(nm[b],'rotation' if T==ROT else 'translation')]=y/np.linalg.norm(y,axis=1,keepdims=True) if T==ROT else y
    return tr,mv,c['duration']
MARGIN=0.0
BAD={'0x5dd759362c8130c7','0xc91e81713ddc7ef0'}   # OpenRage's own deflate can't fit a body back into these two
def deflates(b,s): return all(len(zlib.compress(b[65536*i:65536*(i+1)],9))<=c*(1-MARGIN) for i,(o,c,u) in enumerate(s['streams']))
def check(b,R,sec,use):
    D=parse(b); er=[]
    for k,(s,e) in sec.items():
        q=np.arange(round(s*30),round(e*30)+1,5); T,mv,dur=sampleclip(D,use[k],R['skel'],q/30-s); assert abs(dur-(e-s))<1e-3
        if np.abs(mv-R['mover'][q]).max()>.02: raise AssertionError(f'mover {np.abs(mv-R["mover"][q]).max()}')
        for j,f in enumerate(q):
            p=pose(R['skel'],T,j); o=pose(R['skel'],R['tracks'],f); er+=[np.linalg.norm(p[x]-o[x])*100 for x in ('SKEL_Pelvis','SKEL_Head','SKEL_L_Hand','SKEL_R_Hand','SKEL_L_Foot','SKEL_R_Foot')]
    return float(np.mean(er)),float(np.max(er))
W={}
def winit(names,margin):
    global MARGIN; MARGIN=margin
    S={s['name']:s for s in json.load(open(config.data('slots.json')))}
    for n in names: _,raw,D=slot(S[n]); W[n]=(raw,D,S[n])
def wtry(R,sec,tol,slow,cands):
    """the first of these slots (in order) the dance fits into -> ((slot, body, clips, err), smallest need, tries)"""
    need=None; t=0
    for have,n in cands:
        raw,D,s=W[n]
        if need and have<need*.985: continue
        try: b,nd,hv,use=build(R,sec,raw,D,tol,tol/2,slow)
        except AssertionError: continue
        t+=1
        if nd: need=nd if need is None else min(need,nd)
        if b and deflates(b,s):
            m,x=check(b,R,sec,use)
            if x>(4 if tol<2e-3 else 8): continue     # slot without a track the dance needs
            return (n,b,use,m,x),need,t
    return None,need,t
def _src(i):
    try: return i,source(i)
    except Exception as e: import traceback; return i,traceback.format_exc()[-400:]
if __name__=='__main__':
    t0=time.time(); LIST=config.data('patchlist.json'); redo='--redo' in sys.argv and os.path.exists(LIST); ids=[a for a in sys.argv[1:] if a[0]!='-'] or sorted(x for x in os.listdir(config.NEW) if os.path.exists(os.path.join(config.NEW,x,'info.txt')))
    if redo: MARGIN=.04                                       # pack.py --redo a b = new slots for these, everything else kept
    with mp.Pool(4) as p: S=dict(p.imap_unordered(_src,ids))
    bad={i:v for i,v in S.items() if isinstance(v,str)}; print('sources',len(S)-len(bad),'bad',bad,round(time.time()-t0)); os.makedirs(config.data('bodies'),exist_ok=True)
    slots=[]; taken=config.taken()
    for s in json.load(open(config.data('slots.json'))):
        if any(c['missing'] for c in s['clips']) or s['hash'] in BAD or f"anim/ingame/ambient/scenarios/{s.get('folder','clip_stand')}/hash_"+s['hash'][2:] in taken: continue
        A=s['anims']; g={tuple(sorted(c['anims'])) for c in s['clips']}
        k=max((sum(1 for c in s['clips'] if tuple(sorted(c['anims']))==x),sum(A[i][3] for i in set(x))) for x in g); slots.append((k[1],k[0],s))
    slots.sort(key=lambda x:x[0]); out={k:v for k,v in json.load(open(LIST)).items() if k not in ids} if redo else {}; used={v['dict'] for v in out.values()}
    if redo: used|={v['dict'] for v in json.load(open(LIST)).values()}
    print(len(slots),'slots')
    ex=cf.ProcessPoolExecutor(4,initializer=winit,initargs=([x['name'] for _,_,x in slots if x['name'] not in used],MARGIN))
    def place(i,R,sec,slow=False):
        R={k:R[k] for k in ('tracks','n','rate','mover','skel')}; tries=0
        for tol in (4e-4,7e-4,1.2e-3,2e-3,3e-3):
            need=None; c=[(have,s['name']) for have,k,s in slots if s['name'] not in used and k>=len(sec)]
            fs=[ex.submit(wtry,R,sec,tol,slow,c[j:j+8]) for j in range(0,len(c),8)]; done=None
            for q in fs:
                r=q.result(); tries+=r[-1]
                if r[0]: done=r; [x.cancel() for x in fs]; break
                if r[1]: need=r[1] if need is None else min(need,r[1])
            if done:
                n,b,use,m,x=done[0]; s=SL[n]; used.add(n); open(config.data(f'bodies/{i}.bin'),'wb').write(b)
                out[i]=dict(dict=n,entry=f"anim/ingame/ambient/scenarios/{s.get('folder','clip_stand')}/hash_"+s['hash'][2:],body=f'bodies/{i}.bin',clips=use,ms={k:round((e-a)*1000) for k,(a,e) in sec.items()},streams=len(s['streams']))
                print(f"{i:20}{R['n']/30:6.1f}s {' '.join(f'{k} {e-a:.2f}' for k,(a,e) in sec.items()):36}{' SLOW' if slow else ''} tol {tol} tries {tries} err {m:.2f}/{x:.1f} cm {n[29:]}",flush=True)
                json.dump(out,open(LIST,'w'),indent=1); return True
        print('NO SLOT',i,R['n'],need,'sections',*sec,flush=True); return False
    SL={s['name']:s for _,_,s in slots}
    rest=[i for i in sorted((i for i in S if i not in bad),key=lambda i:-S[i][0]['n']) if not place(i,*S[i][:2])]
    # few slots have 2 or 3 clips: what found none starts with its loop, then also stays on the spot; then at half the frame rate
    for slow,drop in ((False,('intro',)),(False,('intro','move')),(True,()),(True,('intro',)),(True,('intro','move'))):
        again=rest; rest=[]
        for i in again:
            R,sec,inf=S[i]
            if drop and ('loop' not in sec or drop[-1] not in sec): rest.append(i); continue
            if not place(i,*cut(R,{k:v for k,v in sec.items() if k not in drop}),slow): rest.append(i); continue
            if not drop: continue
            config.setinfo(i,**({'introMs':0} if 'intro' in sec else {}),**({'move':'','moveSpeed':0} if 'move' in drop else {}))
            w=os.path.join(config.NEW,i,'intro.wav')
            if 'intro' in sec and os.path.exists(w): os.remove(w)
    print('left out',len(rest),*rest); ex.shutdown(cancel_futures=True)
    print(len(out),'done',round(time.time()-t0),'s')
