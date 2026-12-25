import numpy as np, subprocess as s
SR=44100
import os,tempfile
M=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','music','')
T=tempfile.mkdtemp()
def load(f):
    r=s.run(['ffmpeg','-v','error','-i',f,'-f','f32le','-ac','2','-ar',str(SR),'-'],capture_output=True,check=True).stdout
    return np.frombuffer(r,np.float32).reshape(-1,2).copy()
def save(x,f):
    s.run(['ffmpeg','-v','error','-y','-f','f32le','-ac','2','-ar',str(SR),'-i','-','-b:a','192k',f],input=np.clip(x*0.94,-1,1).astype(np.float32).tobytes(),check=True)
for n in ['arena','boss']:
    a=load(M+n+'.mp3'); m=a.mean(1); H=512
    # log band energies per frame
    N=2048; k=(len(m)-N)//H
    F=np.stack([np.abs(np.fft.rfft(m[i*H:i*H+N]*np.hanning(N))) for i in range(k)])
    ed=np.unique(np.geomspace(2,1000,33).astype(int))
    E=np.log1p(np.stack([F[:,p:q].sum(1) for p,q in zip(ed[:-1],ed[1:])],1))
    D=np.maximum(0,np.diff(E,axis=0,prepend=E[:1]))
    X=np.hstack([(E-E.mean(0))/(E.std(0)+1e-6),(D-D.mean(0))/(D.std(0)+1e-6)])
    fps=SR/H; W=int(2.0*fps)
    rms=np.sqrt(np.convolve(m**2,np.ones(SR//4)/(SR//4),'same'))[::H][:k]
    good=np.median(rms)*0.5
    best=[]
    for st in range(0,int(8*fps),2):
        for en in range(st+int(16*fps),k-W):
            if rms[en:en+W].min()<good: continue
            c=(X[st:st+W:4]*X[en:en+W:4]).mean()/np.sqrt((X[st:st+W:4]**2).mean()*(X[en:en+W:4]**2).mean())
            best.append((c+0.004*(en-st)/fps,c,st,en))
    _,c,st,en=max(best)
    # refine to the sample
    S=st*H; w=int(0.5*SR); ref=m[S:S+w]; off=range(-1024,1025,4)
    o=max(off,key=lambda d:float(np.dot(ref,m[en*H+d:en*H+d+w])) if en*H+d+w<=len(m) else -1e9)
    Epos=en*H+o; cf=int(0.06*SR)
    # loop body starts at S+cf and ends with a crossfade from the end into the start
    t=np.linspace(0,1,cf)[:,None]
    loop=np.concatenate([a[S+cf:Epos],a[Epos:Epos+cf]*np.cos(t*np.pi/2)+a[S:S+cf]*np.sin(t*np.pi/2)])
    save(loop,f'{T}/{n}_loop.mp3')
    s.run(['ffmpeg','-v','error','-y','-f','f32le','-ac','2','-ar',str(SR),'-i','-','-c:a','aac','-b:a','192k',M+f'{n}-loop.m4a'],input=np.clip(loop*0.94,-1,1).astype(np.float32).tobytes(),check=True)
    p=8*SR; save(np.concatenate([loop[-p:],loop[:p]]),f'{T}/{n}_seam.mp3')
    print(n,'similarity',round(float(c),3),'start',round(S/SR,2),'end',round(Epos/SR,2),'loop length',round(len(loop)/SR,2),'jump at wrap',round(float(np.abs(loop[-1]-loop[0]).max()),4))
