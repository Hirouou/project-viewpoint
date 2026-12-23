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
# Everyone speaks over the tank's intercom, as the radio voice does. Pitch stays
# within about two semitones of each speaker's own; further than that the
# vocoder is heard instead of the person.
#       speaker speed  Hz  body growl
CAST={"cap":(6,1.20, 82,.94,.18),"mot":(8,1.28,112,.95,.12),"ati":(7,1.26, 93,.94,.16),"fog":(4,1.24,142,.95,.10),"rad":(9,1.24,100,.92,.22),
      "mar":(5,1.26, 96,.93,.20),"big":(7,1.22, 88,.92,.22),"sol":(8,1.34,122,.95,.16)}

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
    lift,wide=((3.4,1.35) if shout else (1.0,1.0) if hush else (2.4,1.30))
    st=np.clip(st*wide,-9,11)+lift
    st+=rng.normal(size=n)*.2
    g=np.where(v,hz*2**(st/12),0.0)
    # move the resonances; a shout opens the jaw and gives part of it back
    k=sp.shape[1]; fr=np.arange(k)*sr/2/(k-1); w=body
    ls=np.log(sp+1e-16); ls=np.stack([np.interp(fr/w,fr,r) for r in ls])
    # effort: loud voices are bright, not just loud
    db=8.0 if shout else 0.0 if hush else 7.0
    tilt=db*np.clip(np.log2(np.maximum(fr,1)/500),0,2.6)/2.6-np.where(fr>5500,4,0)
    chest=3.0*np.exp(-((np.log2(np.maximum(fr,1)/170))/.7)**2)
    sp=np.exp(ls+(tilt+chest)*np.log(10)/10)
    ap=np.clip(ap+(.12 if hush else .03)*np.clip(fr/2500,0,1),0,1)
    y=pw.synthesize(g,np.ascontiguousarray(sp),np.ascontiguousarray(ap),sr,5.0)
    # growl: every other vocal pulse lands harder, locked to the pitch
    ph=np.cumsum(np.interp(np.arange(len(y))/sr,t,np.where(v,g,hz)))/sr
    on=np.convolve(np.interp(np.arange(len(y))/sr,t,v.astype(float)),np.ones(300)/300,"same")
    d=growl*(1.0 if shout else .4 if hush else .8)*(.7+.3*np.sin(2*np.pi*3.1*np.arange(len(y))/sr+rng.uniform(0,6)))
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
    x=np.tanh(x*(1.0 if hush else 1.5)); x/=np.abs(x).max()
    far=who in("rad","mar","big")
    # radio: narrow, driven, hissing. intercom: the same, closer and cleaner
    lo,hi,drive,hiss,lead,tail=(380,2900,4,.08,.12,.22) if far else (300,3400,3.6 if shout else 2.4 if hush else 3.0,.035,.05,.10)
    x=np.tanh(bp(x,lo,hi,SR)*drive); n=rng.normal(size=len(x)+int(SR*(lead+tail)))
    y=np.zeros(len(n)); a=int(SR*lead); y[a:a+len(x)]=x
    n=bp(n,700,3300,SR,2); y+=n*hiss
    c=.5 if far else .22; h,q=int(SR*.05) if far else int(SR*.025),int(SR*.1) if far else int(SR*.05)
    y[:h]+=n[:h]*c; y[-q:]+=n[-q:]*c*.9; x=y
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
