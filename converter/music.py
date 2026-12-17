"""Music for the GTA VI wheel: VISE can't pause or seek -> every track also gets 'resume points': opus files that start at k*step.
emotewheel\\<id>\\{intro,loop}.wav stays as it is, {intro,loop}_rK.opus = from K*step s to the end. music.json = {id:{intro:[len,step,n],loop:[..]}}"""
import os,json,wave,config,concurrent.futures as cf
import av,numpy as np
from fractions import Fraction
NEW=config.NEW; OUT=config.MUSIC
def pcm(p):
    w=wave.open(p,'rb'); assert w.getsampwidth()==2,p; r=w.getframerate(); c=w.getnchannels(); x=np.frombuffer(w.readframes(w.getnframes()),'<i2').reshape(-1,c); d=len(x)/r
    if c>2: x=x[:,:2]
    f=av.AudioFrame.from_ndarray(np.ascontiguousarray(x).reshape(1,-1),format='s16',layout='stereo' if x.shape[1]==2 else 'mono'); f.sample_rate=r; f.pts=None
    R=av.AudioResampler(format='s16',layout='stereo',rate=48000); o=[g.to_ndarray() for g in R.resample(f)]+[g.to_ndarray() for g in R.resample(None)]
    return np.concatenate(o,1).reshape(-1,2),d
def enc(x,p):
    with av.open(p,'w',format='ogg') as c:
        s=c.add_stream('libopus',rate=48000); s.layout='stereo'; s.bit_rate=96000
        for i in range(0,len(x),48000):
            f=av.AudioFrame.from_ndarray(x[i:i+48000].reshape(1,-1).copy(),format='s16',layout='stereo'); f.sample_rate=48000; f.pts=i; f.time_base=Fraction(1,48000)
            for q in s.encode(f): c.mux(q)
        for q in s.encode(None): c.mux(q)
def one(i):
    r={}
    for k in ('intro','loop'):
        p=f'{NEW}\\{i}\\{k}.wav'
        if not os.path.exists(p): continue
        x,d=pcm(p); step=max(1.0,round(d/24*2)/2); n=max(0,int((d-.6)//step)); os.makedirs(f'{OUT}\\{i}',exist_ok=True)
        x=x.copy()
        for j in range(1,n+1):
            q=f'{OUT}\\{i}\\{k}_r{j}.opus'
            if os.path.exists(q) and os.path.getsize(q)>200 and open(q,'rb').read(4)==b'OggS': continue
            y=x[int(j*step*48000):].copy(); m=min(480,len(y)); y[:m]=(y[:m]*np.linspace(0,1,m)[:,None]).astype('<i2'); enc(y,q)
        r[k]=[round(d,4),step,n]
    return i,r
if __name__=='__main__':
    ids=[d for d in os.listdir(NEW) if os.path.exists(f'{NEW}\\{d}\\info.txt')]; M={}
    with cf.ProcessPoolExecutor(3) as p:
        for i,r in p.map(one,ids): M[i]=r
    json.dump(M,open(config.data('music.json'),'w'),indent=0); t=sum(os.path.getsize(os.path.join(d,f)) for d,_,ff in os.walk(OUT) for f in ff); print(len(M),'emotes',round(t/1e6),'MB, longest',max(v[0] for r in M.values() for v in r.values()))
