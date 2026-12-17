"""Emote folder -> joined animation + sections (intro/loop/move)."""
import os,json,glob,numpy as np,psa
from psa import qm,qn
def cat(a,b,skip): a=dict(a); a['rot']=np.concatenate([a['rot'],b['rot'][skip:]]); a['pos']=np.concatenate([a['pos'],b['pos'][skip:]]); a['n']=len(a['rot']); return a
def ang(p,q): return np.degrees(2*np.arccos(np.clip(abs((p*q).sum(-1)),0,1)))
def to30(a):
    s=int(round(a['rate']/30))
    if s>=2: a=dict(a,rot=a['rot'][::s],pos=a['pos'][::s]); a['n']=len(a['rot'])
    a['rate']=30.0; return a
def speed(a,s):
    """clip played s times as fast (AnimPlayRate, RateScale), 30 fps again"""
    if abs(s-1)<1e-3: return a
    m=int(round((a['n']-1)/s))+1; x=np.linspace(0,a['n']-1,m); k=np.minimum(x.astype(int),a['n']-2); w=(x-k)[:,None,None]; p,q=a['rot'][k],a['rot'][k+1]; q=np.where((p*q).sum(-1,keepdims=True)<0,-q,q)
    return dict(a,rot=qn(p*(1-w)+q*w),pos=a['pos'][k]*(1-w)+a['pos'][k+1]*w,n=m)
def rates(d): # montage RateScale, play rate of its segments
    for j in glob.glob(glob.escape(d)+'/*.json'):
        for o in json.load(open(j,encoding='utf-8')):
            if o.get('Type')=='AnimMontage': P=o['Properties']; g=[x.get('AnimPlayRate',1) for t in P['SlotAnimTracks'] if t['SlotName'] in('FullBody','DefaultSlot') for x in t['AnimTrack']['AnimSegments']]; return (g[0] if g else 1),P.get('RateScale',1)
    return 1,1
def montage(d,main,pr):
    for j in glob.glob(glob.escape(d)+'/*.json'):
        for o in json.load(open(j,encoding='utf-8')):
            if o.get('Type')!='AnimMontage': continue
            for t in o['Properties']['SlotAnimTracks']:
                if t['SlotName']!='FullBody': continue
                g=[(x['AnimReference']['ObjectName'].split("'")[1],x['AnimStartTime'],x['AnimEndTime']) for x in t['AnimTrack']['AnimSegments']]
                f={os.path.splitext(os.path.basename(p))[0]:p for p in main}
                if any(x[0] not in f for x in g) or (len({x[0] for x in g})<2 and g[0][1]<.05): return None
                A=None
                for k,(s,a,e) in enumerate(g):
                    q=speed(to30(psa.read(f[s])),pr); i=int(round(a/pr*30)); m=min(q['n'],int(round(e/pr*30))+1); q['rot']=q['rot'][i:m]; q['pos']=q['pos'][i:m]; q['n']=len(q['rot'])
                    if A is None: A=q
                    else:
                        A['rot']=np.concatenate([A['rot'][:-1],q['rot']]); A['pos']=np.concatenate([A['pos'][:-1],q['pos']]); A['n']=len(A['rot'])
                return A,0
    return None
def load(d):
    mv={}; pr,rs=rates(d)
    f=os.path.join(d,'moving.txt')
    if os.path.exists(f): mv=dict(l.split('=',1) for l in open(f,encoding='utf-8').read().splitlines() if '=' in l)
    trav=lambda p:(os.path.basename(p).lower()==mv.get('traversalPsa','').lower()) if mv else '_travers' in p.lower()
    ps=sorted(glob.glob(glob.escape(d)+'/*.psa')); main=[p for p in ps if not trav(p)]; tr=[p for p in ps if trav(p)]
    if not main: main=ps
    main.sort(key=lambda p:0 if '_CMM' in p else 1); p=main[0]; stem=os.path.splitext(os.path.basename(p))[0]; loop=end=None; loops=True; secs=[]
    for j in glob.glob(glob.escape(d)+'/*.json'):
        try: J=json.load(open(j,encoding='utf-8'))
        except Exception: continue
        for o in J if isinstance(J,list) else []:
            if o.get('Type')!='AnimMontage': continue
            P=o['Properties']; secs=P.get('CompositeSections',[]); l=[x for x in secs if x['SectionName']==x['NextSectionName']]
            if l: loop=l[0]['LinkValue']
            else: loops=any(int(g.get('LoopingCount',1))>1 for t in P['SlotAnimTracks'] for g in t['AnimTrack']['AnimSegments'])
            for t in P['SlotAnimTracks']:
                for g in t['AnimTrack']['AnimSegments']:
                    if (g.get('AnimReference') or {}).get('ObjectName')==f"AnimSequence'{stem}'": end=max(end or 0,g['AnimEndTime'])
            if loops and loop is not None and end is not None:
                a=[x['LinkValue'] for x in secs if loop+.01<x['LinkValue']<end-.01]
                if a: end=min(a)
    A=speed(to30(psa.read(p)),pr)
    if end is not None: end/=pr
    for ap in glob.glob(glob.escape(d)+'/additive/*.psa'):
        D=psa.read(ap); ix={n:i for i,n in enumerate(A['names'])}
        for b,n in enumerate(D['names']):
            if n not in ix or (np.linalg.norm(D['pos'][:,b],axis=1).max()<.001 and abs(D['rot'][:,b,3]).min()>.9999): continue
            k=np.minimum(D['n']-1,np.round(np.arange(A['n'])*D['rate']/A['rate']).astype(int)); A['rot'][:,ix[n]]=qn(qm(D['rot'][k,b],A['rot'][:,ix[n]])); A['pos'][:,ix[n]]+=D['pos'][k,b]
    has=lambda f,t:(lambda n:n.endswith(t) or t+'_' in n)(os.path.splitext(os.path.basename(f))[0].lower())
    pi=next((f for f in main if has(f,'_intro')),None); pl=next((f for f in main if has(f,'_loop')),None)
    if pi and pl:
        a,b=speed(to30(psa.read(pi)),pr),speed(to30(psa.read(pl)),pr); skip=1 if ang(a['rot'][-1],b['rot'][0]).max()<.5 else 0; j=a['n']-1 if skip else a['n']; A=cat(a,b,skip); loop=j/30; loops=True; end=None
    elif joint:=montage(d,main,pr):                    # several sequences in a row, or one that doesn't start at 0
        A,c0=joint; end=None
        if loop is not None:                        # loop section .. the next section's start (Ride The Pony: Start, Loop, End)
            nx=[x['LinkValue'] for x in secs if x['LinkValue']>loop+.01]; end=min(nx) if nx else None
    n=A['n']
    if end is not None: n=min(n,int(round(end*30))+1)
    lf=int(round((loop or 0)*30)) if loops else 0; lf=min(lf,n-2)
    for k in('rot','pos'): A[k]=A[k][:n]
    A['n']=n
    key=[i for i,x in enumerate(A['names']) if x in('pelvis','spine_03','head','upperarm_l','upperarm_r','lowerarm_l','lowerarm_r','thigh_l','thigh_r','calf_l','calf_r')]
    seam=float(ang(A['rot'][-1][key],A['rot'][lf][key]).max()); closed=False
    if not loops and seam<.5 and secs and secs[-1]['NextSectionName'] not in ('None',) and n>60: loops=True   # Neighborly Hang: next section "loop" was cooked away
    if loops and seam>5.0:                          # montage loop point misses, but the last frame equals another frame exactly (EsDeeKid)
        h=ang(A['rot'][-1][key],A['rot'][:n//2][:,key]).max(1); q=int(h.argmin())
        if h[q]<.2: lf=q; seam=float(h[q])
    if loops and seam>2.0:                          # the last frame is one step before the loop start -> add the closing frame
        for k in('rot','pos'): A[k]=np.concatenate([A[k],A[k][lf:lf+1]])
        A['n']=n=n+1; closed=True
    T=None
    if mv.get('moving')=='1' and tr:
        T=speed(to30(psa.read(tr[0])),pr); m=min(T['n'],n); off=0 if not loops or abs(m-(n-lf))<=2 else lf
        for k in('rot','pos'): T[k]=T[k][off:m]
        T['n']=m-off
        if closed and T['n']==n-lf-1:
            for k in('rot','pos'): T[k]=np.concatenate([T[k],T[k][:1]])
            T['n']+=1
    if abs(rs-1)>1e-3: A=speed(A,rs); lf=min(int(round(lf/rs)),A['n']-2); n=A['n']; T=speed(T,rs) if T else T
    return dict(main=A,loopFrame=lf,loops=loops,n=n,seam=seam,closed=closed,move=T,moving=mv,secs=[(x['SectionName'],round(x['LinkValue'],2),x['NextSectionName']) for x in secs],psa=os.path.basename(p))
