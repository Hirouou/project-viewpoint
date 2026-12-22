"""Render every line in story/story.json to audio/voz/<id>.ogg.

Speech: Supertonic 3 (Supertone, OpenRAIL-M weights) through sherpa-onnx, then
directed with the WORLD vocoder: heavier bodies (formants), wider pitch swings,
vocal effort and throat growl that follow the voice, then intercom or radio.
Usage: python voices.py <dir with x_super/ and the models> [n i]   (shard i of n)
"""
import sys, os, json, hashlib, subprocess, zlib, warnings
warnings.filterwarnings("ignore")
import numpy as np, pyworld as pw
from scipy.signal import butter, sosfilt, resample_poly
HERE=os.path.dirname(os.path.abspath(__file__)); ROOT=os.path.join(HERE,"..")
os.chdir(sys.argv[1]); sys.path.insert(0,HERE)
from voice_model import raw
OUT=os.path.join(ROOT,"audio","voz"); os.makedirs(OUT,exist_ok=True)
SR=22050
#       speaker speed  Hz  body growl   (body<1: longer throat, bigger chest)
CAST={"cap":(6,1.22, 92,.885,.34),"mot":(8,1.36,116,.94,.20),"ati":(7,1.30,101,.90,.28),"fog":(4,1.28,158,.90,.22),"rad":(9,1.24,100,.92,.22)}

def bp(x,lo,hi,sr,n=4): return sosfilt(butter(n,[lo,min(hi,sr*.49)],"band",fs=sr,output="sos"),x)

def trim(x):
    e=np.convolve(np.abs(x),np.ones(400)/400,"same"); i=np.where(e>e.max()*.03)[0]
    return x[max(i[0]-250,0):i[-1]+900]

def squash(x,sr,amount):
    w=int(sr*.012); e=np.sqrt(np.convolve(x*x,np.ones(w)/w,"same"))+3e-3
    return x*(e.max()/e)**amount

def direct(x,sr,hz,body,growl,shout,hush,rng):
    """Re-perform a neutral reading: same words, another throat and temper."""
    f0,t=pw.harvest(x,sr,f0_floor=55,f0_ceil=480,frame_period=5.0); f0=pw.stonemask(x,f0,t,sr)
    sp=pw.cheaptrick(x,f0,t,sr); ap=pw.d4c(x,f0,t,sr); v=f0>0
    n=len(f0); med=np.median(f0[v]); st=np.zeros(n); st[v]=12*np.log2(f0[v]/med)
    lift,wide=((6.0,1.30) if shout else (-1.5,.80) if hush else (2.8,1.35))
    st=np.clip(st*wide,-9,11)+lift
    if shout:
        # attack on the first word, and a drop at the end like an order
        u=np.linspace(0,1,n); st+=2.2*np.exp(-u*5)-2.5*np.clip((u-.8)/.2,0,1)
    st+=rng.normal(size=n)*(.35 if shout else .2)
    g=np.where(v,hz*2**(st/12),0.0)
    # move the resonances; a shout opens the jaw and gives part of it back
    k=sp.shape[1]; fr=np.arange(k)*sr/2/(k-1); w=body*(1.05 if shout else 1.0)
    ls=np.log(sp+1e-16); ls=np.stack([np.interp(fr/w,fr,r) for r in ls])
    # effort: loud voices are bright, not just loud
    db=10.0 if shout else 0.0 if hush else 7.0
    tilt=db*np.clip(np.log2(np.maximum(fr,1)/500),0,2.6)/2.6-np.where(fr>5500,4,0)
    chest=3.0*np.exp(-((np.log2(np.maximum(fr,1)/170))/.7)**2)
    sp=np.exp(ls+(tilt+chest)*np.log(10)/10)
    ap=np.clip(ap+(.45 if hush else .07 if shout else .03)*np.clip(fr/2500,0,1),0,1)
    y=pw.synthesize(g,np.ascontiguousarray(sp),np.ascontiguousarray(ap),sr,5.0)
    # growl: every other vocal pulse lands harder, locked to the pitch
    ph=np.cumsum(np.interp(np.arange(len(y))/sr,t,np.where(v,g,hz)))/sr
    on=np.convolve(np.interp(np.arange(len(y))/sr,t,v.astype(float)),np.ones(300)/300,"same")
    d=growl*(1.25 if shout else .5 if hush else .8)*(.7+.3*np.sin(2*np.pi*3.1*np.arange(len(y))/sr+rng.uniform(0,6)))
    return y*(1-on*d*(.5+.5*np.cos(np.pi*2*ph*.5)))

def act(who,text):
    rng=np.random.default_rng(zlib.crc32((who+text).encode()))
    sid,sp,hz,body,growl=CAST[who]; shout=text[0]=="!"; hush=text[0]=="~"
    t=text.lstrip("!~").replace("Homem-bomba","Homem bomba")
    sp*=(1.10 if shout else .94 if hush else 1.0)*(.80 if len(t)<12 else .90 if len(t)<20 else 1.0)  # one-word lines need room
    x,sr=raw(sid,t,sp); x=resample_poly(x,24000,sr) if sr!=24000 else x
    x=trim(np.ascontiguousarray(x)/np.abs(x).max())
    x=direct(np.ascontiguousarray(x),24000,hz*rng.uniform(.98,1.03),body,growl,shout,hush,rng)
    x=resample_poly(x,SR,24000); x/=np.abs(x).max()
    x=squash(x,SR,.45 if shout else .30); x/=np.abs(x).max()
    if shout: x=np.tanh(x*2.4)
    elif not hush: x=np.tanh(x*1.5)
    x/=np.abs(x).max()
    if who=="rad":
        x=np.tanh(bp(x,380,2900,SR)*4); n=rng.normal(size=len(x)+int(SR*.34))
        y=np.zeros(len(n)); a=int(SR*.12); y[a:a+len(x)]=x
        n=bp(n,700,3300,SR,2); y=y+n*.08; y[:int(SR*.05)]+=n[:int(SR*.05)]*.5; y[-int(SR*.1):]+=n[-int(SR*.1):]*.45
        x=y
    else:
        # throat mic in a steel box: chest kept, short metallic reflections
        d=bp(x,85,6000,SR,2); r=np.zeros(len(d)+4000); r[:len(d)]=d
        for ms,g in((7,.18),(13,.14),(23,.11),(41,.07),(67,.05)):
            k=int(SR*ms/1000); r[k:k+len(d)]+=d*g
        x=np.tanh(r*1.3)
    x/=np.abs(x).max(); return x*(.62 if hush else (.97 if shout else .82))

def lines():
    s=json.load(open(os.path.join(ROOT,"story","story.json"),encoding="utf8")); L=set()
    for b in s["barks"].values(): L|={tuple(a) for a in b}
    for c in s["chats"]: L|={tuple(a) for a in c}
    for m in s["missions"]:
        for sh in m["cut"]+m.get("end",[]): L|={tuple(a) for a in sh[1:]}
        for st in m["steps"]:
            if st[0] in("say","talk"): L|={tuple(a) for a in st[1:]}
    return sorted(L)

if __name__=="__main__":
    L=lines(); n,i=(int(sys.argv[2]),int(sys.argv[3])) if len(sys.argv)>3 else (1,0); tot=0
    for who,text in L[i::n]:
        f=os.path.join(OUT,hashlib.md5(f"{who}|{text}".encode()).hexdigest()[:10]+".ogg")
        if os.path.exists(f): continue
        x=act(who,text); tot+=len(x)/SR
        subprocess.run(["ffmpeg","-y","-loglevel","error","-f","s16le","-ar",str(SR),"-ac","1","-i","-","-c:a","libvorbis","-q:a","2",f],input=(x*32000).astype(np.int16).tobytes(),check=True)
    print(len(L),"lines total; shard seconds",round(tot))
