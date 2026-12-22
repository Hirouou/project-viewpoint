"""Render every line in story/story.json to audio/voz/<id>.ogg.

Speech: Piper pt_BR/pt_PT voices (CC0 datasets) and Kokoro pf_dora (Apache 2.0),
then acted up: faster delivery, pitch, drive, room, and intercom or radio colour.
Usage: python voices.py <dir with say.py and the models> [n i]   (shard i of n)
"""
import sys, os, json, hashlib, subprocess, zlib
import numpy as np
HERE=os.path.dirname(os.path.abspath(__file__)); ROOT=os.path.join(HERE,"..")
os.chdir(sys.argv[1]); sys.path.insert(0,sys.argv[1])
from say import raw, bp, resample_poly
OUT=os.path.join(ROOT,"audio","voz"); os.makedirs(OUT,exist_ok=True)
SR=22050
#        voice  speed  pitch
CAST={"cap":("faber",1.12,0.93),"mot":("cadu",1.30,1.05),"ati":("jeff",1.24,0.97),"fog":("dora",1.18,1.03),"rad":("tugao",1.16,1.0)}

def trim(x):
    e=np.convolve(np.abs(x),np.ones(400)/400,"same"); i=np.where(e>e.max()*.025)[0]
    return x[max(i[0]-300,0):i[-1]+900]

def squash(x,sr,amount):
    w=int(sr*.012); e=np.sqrt(np.convolve(x*x,np.ones(w)/w,"same"))+1e-3
    return x*(e.max()/e)**amount

def act(who,text):
    rng=np.random.default_rng(zlib.crc32((who+text).encode()))
    v,sp,pi=CAST[who]; shout=text[0]=="!"; hush=text[0]=="~"
    t=text.lstrip("!~").replace("Homem-bomba","Homem bomba")
    sp*=1.16 if shout else (.90 if hush else 1.0); pi*=1.09 if shout else (.97 if hush else 1.0)
    pi*=rng.uniform(.985,1.02)
    x,sr=raw(v,t,sp/pi); x=trim(x/np.abs(x).max())
    # resample for pitch; speed above already compensates the length
    x=resample_poly(x,int(1000*SR/sr/pi),1000); x/=np.abs(x).max()
    if shout:
        # a raised voice: harder squeeze, brighter mids, throat grit
        x=squash(x,SR,.55); x/=np.abs(x).max()
        x=x+.9*bp(x,1100,3600,SR,2); x=np.tanh(x*3.2)
        f=34+rng.uniform(-4,6); x*=1+.12*np.sin(2*np.pi*f*np.arange(len(x))/SR+3*np.sin(np.arange(len(x))/SR*19))
    elif hush:
        n=rng.normal(size=len(x)); w=400; e=np.convolve(np.abs(x),np.ones(w)/w,"same")
        x=.55*x+bp(n,900,6000,SR,2)*e*1.0
    else: x=squash(x,SR,.3)
    x/=np.abs(x).max()
    if who=="rad":
        x=np.tanh(bp(x,420,2700,SR)*5); n=rng.normal(size=len(x)+int(SR*.34))
        y=np.zeros(len(n)); a=int(SR*.12); y[a:a+len(x)]=x
        n=bp(n,700,3300,SR,2); y=y+n*.10; y[:int(SR*.05)]+=n[:int(SR*.05)]*.5; y[-int(SR*.1):]+=n[-int(SR*.1):]*.45
        x=y
    else:
        # throat mic in a steel box: band limit plus short metallic reflections
        d=bp(x,170,5200,SR,2); r=np.zeros(len(d)+4000); r[:len(d)]=d
        for ms,g in((7,.24),(13,.18),(23,.14),(41,.09),(67,.06)):
            k=int(SR*ms/1000); r[k:k+len(d)]+=d*g
        x=np.tanh(r*1.5)
    x/=np.abs(x).max(); return x*(.5 if hush else (.95 if shout else .72))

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
