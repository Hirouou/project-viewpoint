"""Score and mix. All synthesised here; effects come from the game's own sounds."""
import numpy as np, json, wave, os, sys
from scipy.signal import butter, sosfilt, resample_poly, fftconvolve
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from edl import *
SR=44100; N=int(TOTAL*SR); S='/tmp/claude-0/s/462489978673/scratchpad/trailer/'; A='/home/user/project-viewpoint/tank-coop/audio/'
rng=np.random.default_rng(3)
def filt(x,f,k='low',o=2):
    return sosfilt(butter(o,np.clip(f,10,SR*.48),k,fs=SR,output='sos'),x)
def tt(d): return np.arange(int(d*SR))/SR
mus=np.zeros((N,2)); wet=np.zeros((N,2)); fx=np.zeros((N,2)); fwet=np.zeros((N,2)); vo=np.zeros((N,2)); vwet=np.zeros((N,2))
def put(bus,t,x,g=1,pan=0.,send=None,sg=.3):
    i=int(t*SR)
    if i<0: x=x[-i:]; i=0
    m=min(len(x),N-i)
    if m<=0: return
    st=np.stack([x[:m]*np.cos((pan+1)*np.pi/4),x[:m]*np.sin((pan+1)*np.pi/4)],1)*g*1.2
    bus[i:i+m]+=st
    if send is not None: send[i:i+m]+=st*sg
def env(n,a,r):
    e=np.ones(n); a=int(a*SR); r=int(r*SR); a=min(a,n); r=min(r,n)
    e[:a]*=np.linspace(0,1,a)**1.5; e[n-r:]*=np.linspace(1,0,r)**1.5; return e
hz=lambda m:440*2**((m-69)/12)
def strings(m,d,bright=900,a=.6,r=.9,trem=0,voices=7):
    """ensemble: detuned saws, slow vibrato, bow noise"""
    t=tt(d); L=np.zeros(len(t)); f=hz(m)
    for v in range(voices):
        det=2**(rng.normal(0,.055)/12); vib=1+.0028*np.sin(2*np.pi*rng.uniform(4.6,6)*t+rng.uniform(0,6))
        ph=np.cumsum(f*det*vib)/SR+rng.random()
        L+=2*(ph%1)-1
    L=L/voices+rng.normal(size=len(t))*.012
    if trem: L*=.55+.45*np.abs(np.sin(np.pi*trem*t))
    return filt(filt(L,bright,o=2),50,'high')*env(len(t),a,r)
def horn(m,d,g=1.):
    """low brass with a blare that opens and closes"""
    t=tt(d); f=hz(m); x=np.zeros(len(t))
    for v in range(5):
        ph=np.cumsum(f*2**(rng.normal(0,.05)/12)*(1+.012*np.exp(-t*9)))/SR+rng.random()
        x+=2*(ph%1)-1
    x/=5; b=np.minimum(t/.09,1)*np.exp(-t*1.1/d*2.2)
    lo=filt(x,260); hi=filt(x,1900); y=lo+(hi-lo)*b
    return np.tanh(y*2.6)*env(len(t),.03,d*.55)*g
def drum(f=52,d=1.1,snap=.5):
    t=tt(d); p=np.cumsum(f*(1+2.1*np.exp(-t*30)))/SR
    x=np.sin(2*np.pi*p)*np.exp(-t*4.2)+filt(rng.normal(size=len(t)),900)*np.exp(-t*26)*snap*2.4
    return np.tanh(x*1.7)
def tom(f=95): 
    t=tt(.6); p=np.cumsum(f*(1+.9*np.exp(-t*34)))/SR
    return np.tanh((np.sin(2*np.pi*p)*np.exp(-t*8)+filt(rng.normal(size=len(t)),2600,'low')*np.exp(-t*42)*.9)*1.5)
def anvil():
    t=tt(1.6); x=sum(np.sin(2*np.pi*f*t+i)*np.exp(-t*(3+i*1.3)) for i,f in enumerate([523,1187,1733,2411,3307,4519]))/4
    return x+filt(rng.normal(size=len(t)),3500,'high')*np.exp(-t*70)*.7
def tick():
    t=tt(.08); return filt(rng.normal(size=len(t)),5200,'high')*np.exp(-t*85)
def sub(d=3.5,f=38):
    t=tt(d); return np.sin(2*np.pi*np.cumsum(f*(1+.9*np.exp(-t*3)))/SR)*np.exp(-t*1.25)*env(len(t),.004,.3)
def riser(d,lo=200,hi=7000):
    t=tt(d); n=rng.normal(size=len(t)); out=np.zeros(len(t)); k=24; B=len(t)//k+1
    for i in range(k):
        f=lo*(hi/lo)**(i/k); seg=filt(n,[f*.7,min(f*1.5,20000)],'band',1); a=np.clip(1-np.abs(np.arange(len(t))/B-i-.5),0,1); out+=seg*a
    s=np.sin(2*np.pi*np.cumsum(hz(38)*2**(t/d*2))/SR)*.25
    return (out*1.6+s)*(t/d)**2.4
def bell(m=50,d=7.):
    t=tt(d); f=hz(m); P=[(.5,1,.35),(1,.8,.6),(1.19,.6,.9),(1.5,.4,1.1),(2,.6,1.3),(2.66,.3,2.2),(3.01,.25,2.6),(4.17,.15,4)]
    return sum(a*np.sin(2*np.pi*f*r*t+i)*np.exp(-t*k) for i,(r,a,k) in enumerate(P))*.5+filt(rng.normal(size=len(t)),2500)*np.exp(-t*50)*.4
def piano(m,d=4.):
    t=tt(d); f=hz(m); return sum(np.sin(2*np.pi*f*h*np.sqrt(1+.0004*h*h)*t)*np.exp(-t*(.7+.55*h))/h**1.25 for h in range(1,9))*env(len(t),.003,.4)*.6
def impact(t,g=1.):
    put(mus,t,sub(),.85*g); put(mus,t,drum(44,1.8,.9),.8*g,0,wet,.6)
    put(mus,t,filt(rng.normal(size=int(.9*SR)),1500)*np.exp(-tt(.9)*7),.7*g,0,wet,.6)
# ------------------------------------------------ key D minor; bell motif D-F-C#
def chord(t,ms,d,g,bright=900,trem=0,a=.8):
    for i,m in enumerate(ms): put(mus,t,strings(m,d,bright,a,1.2,trem),g/len(ms)**.5,(i/(max(len(ms)-1,1))*2-1)*.65,wet,.5)
# I: cold open
put(mus,0,strings(26,13,240,3,3),.5); chord(3,[38,45],9.5,.20,420,a=2.5); chord(8,[62,65],4.6,.10,1200,a=1.8)
for t,m in((3.2,74),(5.7,77),(8.2,73),(10.7,74)): put(mus,t,piano(m,5),.22,.2,wet,1.0)
put(mus,2.95,bell(38,8),.30,0,wet,.9)
# campfire: warm
chord(12,[38,45,53,57],5.4,.24,700,a=1.4); chord(17,[34,46,53,62],5.4,.26,800,a=1.0)
for t,m in((12.2,62),(13.2,65),(14.2,69),(15.7,67),(17.2,70),(18.2,69),(19.7,65),(20.7,64)): put(mus,t,piano(m,4.5),.24,-.15,wet,.9)
impact(22,.8); put(mus,22,horn(26,2.2),.32,0,wet,.5)
# machine wakes: ticking, pulse that builds
for i in range(18):
    t=24+i*.5
    if t<31: put(mus,t,drum(58,.7,.3),.20+.018*i,0,wet,.25)
    if t<31 and i>3: put(mus,t+.25,tick(),.10,.4)
chord(24,[38,45,50],7.2,.22,650,trem=4,a=1.0)
for i in range(28):
    t=24+i*.25; put(mus,t,filt(strings([38,38,41,38,45,38,44,41][i%8],.24,500+i*45,.01,.1,voices=4),60,'high'),.17+.005*i,-.2)
impact(31,.95); put(mus,31,horn(26,2.4),.42,0,wet,.6); put(mus,31,anvil(),.20,.2,wet,.7)
# II: listening. nearly nothing, a clock, a high note that will not resolve
put(mus,33,strings(26,14,200,2,.6),.42); chord(34,[86,87],12.6,.075,5200,trem=9,a=5)
for i in range(16):
    t=33+i*.5
    if t<41: put(mus,t,tick(),.12,-.4 if i%2 else .4,wet,.5)
put(mus,37,bell(26,5),.20,0,wet,1); 
for i in range(12): 
    t=41.2+i*.44; put(mus,t,drum(46,.5,.05),.34); put(mus,t+.15,drum(42,.5,.05),.24)
put(mus,44.0,riser(3.1),.42,0,wet,.3)
# III: the drop
def groove(a,b,lvl=1.,dense=False):
    k=0; t=a
    while t<b-1e-6:
        s=k%16
        if s in(0,3,6,10,12): put(mus,t,drum(50,1.0,.7),(.62 if s in(0,6) else .44)*lvl,0,wet,.22)
        if s in(4,12): put(mus,t,tom(120),.40*lvl,.25,wet,.5); put(mus,t,anvil(),.09*lvl,-.3,wet,.6)
        if s in(7,9,14,15) or dense: put(mus,t,tom([95,82,110,72][k%4]),.24*lvl,-.4+.2*(k%5),wet,.3)
        if s%2==0: put(mus,t,tick(),.10*lvl,.5)
        m=[38,38,50,38,41,38,50,44][k%8]
        put(mus,t,np.tanh(strings(m,.15,1700,.004,.05,voices=4)*2.2),.17*lvl,-.25 if k%2 else .25,wet,.15)
        k+=1; t=a+k*.125
impact(48,1.1); groove(48,60)
for t,m in((48,26),(50,26),(52,29),(54,25),(56,26),(58,32)): put(mus,t,horn(m,1.9),.36,0,wet,.5); put(mus,t,horn(m+12,1.9),.20,.2,wet,.5)
for t,c in((48,[62,65,69]),(52,[60,65,68]),(54,[61,64,67]),(56,[62,65,69]),(58,[62,65,68])): chord(t,c,2.2 if t!=48 else 4.2,.20,2600,trem=8,a=.05)
put(mus,58,riser(2),.28)
# the bell stops everything
impact(60,1.1); put(mus,60,bell(38,9),.60,0,wet,1.0); put(mus,60.02,bell(26,9),.35,0,wet,1.0)
put(mus,61,strings(26,6.5,260,1,.4),.45); chord(62,[50,51],5,.13,900,trem=6,a=3); chord(64.5,[74,75,80],2.6,.10,3800,trem=10,a=2)
put(mus,65.6,horn(26,1.6),.5,0,wet,.6); put(mus,65.6,horn(25,1.6),.3,0,wet,.6)
put(mus,65.0,riser(2.0,150,4000),.30)
# IV: it does not fall
impact(67,.8); groove(67,68.2,.55); groove(69,71,.9)
for t,m in((69,26),(70,25)): put(mus,t,horn(m,1.0),.4,0,wet,.5); put(mus,t,horn(m+12,1.0),.22,0,wet,.5)
chord(71,[49,50],2.2,.18,1200,trem=8,a=.1); put(mus,71,strings(26,2,300,.1,.3),.4)
impact(73,1.0); groove(73,78)
for t,m in((73,26),(74,27),(75,26),(76.5,29)): put(mus,t,horn(m,1.4),.40,0,wet,.5); put(mus,t,horn(m+12,1.4),.22,0,wet,.5)
chord(73,[62,65,68],2.2,.18,2600,8,.05); chord(75,[61,64,70],3.1,.20,2800,8,.05)
impact(78,1.0); groove(78,84,1.0,True)
for i,(t,m) in enumerate(((78,26),(79,29),(80,31),(81,32),(82.5,33),(83.5,33))): put(mus,t,horn(m,1.3),.42,0,wet,.5); put(mus,t,horn(m+12,1.3),.26,0,wet,.5)
for t,c in((78,[62,65,69,74]),(79,[65,69,74,77]),(80,[67,70,74,79]),(81,[68,71,74,80]),(82.5,[69,73,76,81])): chord(t,c,1.6,.24,3600,16,.03)
put(mus,80,riser(4.0,200,9000),.42)
# breath, one shot, the name
put(mus,84,strings(26,2.2,200,.1,.2),.35)
for t in(84.3,85.1): put(mus,t,drum(46,.5,.05),.5); put(mus,t+.16,drum(42,.5,.05),.35)
impact(87,1.25); put(mus,87,bell(38,9),.45,0,wet,1)
for m,g in((26,.42),(38,.34),(45,.24),(50,.2)): put(mus,87,horn(m,4.6),g,(m-38)/40,wet,.7)
chord(87,[50,57,62,65,69,74],6.0,.42,2600,a=.05); chord(90,[86,89],3,.05,5000,a=1)
put(mus,89,drum(50,1.2,.6),.5,0,wet,.5); put(mus,91,drum(50,1.2,.6),.35,0,wet,.5)
# stinger: just the fire
put(mus,93.5,piano(62,4),.12,0,wet,1); put(mus,99.0,piano(50,3),.14,0,wet,1); put(mus,99.0,piano(57,3),.10,0,wet,1)
# ------------------------------------------------ effects
def rd(p):
    w=wave.open(p); x=np.frombuffer(w.readframes(w.getnframes()),np.int16)/32768.; x=x.reshape(-1,w.getnchannels()).mean(1)
    r=w.getframerate(); return x if r==SR else resample_poly(x,SR,r)
C={}
TAKES={'mg':5,'bow':5,'carbine':3,'cannon':2,'explosion':3,'hull_hit':2}; LAST={}
def snd(n):
    if n in TAKES:  # another recording every time
        k=int(rng.integers(1,TAKES[n]+1)); k=k%TAKES[n]+1 if k==LAST.get(n) else k; LAST[n]=k; n=f'{n}_{k}'
    if n not in C: C[n]=rd(A+n+'.wav')
    return C[n]
def bed(n,t,d,g,cut=None,f=.25):
    x=np.resize(snd(n),int(d*SR)).copy()
    if cut: x=filt(x,cut)
    put(fx,t,x*env(len(x),f,f),g)
INS={'furnace','seat','scan','listen','mgpov','load','hit','aim','faces','burn','levers'}
MOVE={'wheels':.5,'roll':.8,'seat':.3,'mgside':.3,'mgpov':.2,'cannon':.4,'cling':.4,'beam':.5,'charge':.9,'levers':.6,'tracers':.3,'hit':.25}
bed('radio',0,3.2,.12); bed('wind',0,13,.35,f=1.5); bed('wind',93,7.5,.20,f=.6)
for a,d in((12,10),(93,7.5)):  # fire crackle
    n=int(d*SR); x=filt(rng.normal(size=n),500)*.10
    for i in rng.integers(0,n-900,int(d*16)): x[i:i+900]+=rng.normal(size=900)*np.exp(-np.arange(900)/110)*rng.uniform(.1,.8)
    put(fx,a,filt(x,[200,6500],'band',1)*env(n,.5,.6),.30)
for t0,name,d in E:
    if name[:2]=='T:' or name in('black','TITLE','camp','smoker','ana','stinger'): continue
    if name in MOVE:
        bed('engine',t0,d,.55*MOVE[name]+.1,900 if name in INS else 4000,.08); bed('tracks',t0,d,.7*MOVE[name],700 if name in INS else None,.08)
    if name in INS: bed('furnace',t0,d,.22,None,.08)
    else: bed('wind',t0,d,.22,None,.08)
    f=S+'full/'+name+'.json'
    if not os.path.exists(f): print('no cues',name); continue
    last={}
    for t,w,dist,x in json.load(open(f)):
        g=min(1,16/(dist+6)); T=t0+t
        def p(n,v,rate=1.,sg=.25):
            y=snd(n)
            if rate!=1: y=resample_poly(y,100,int(100*rate))
            y=y[:int(4*SR)]; put(fx,T,y,v,rng.uniform(-.25,.25),fwet,sg)
        if w=='mg': p({'bow':'bow','cling':'carbine'}.get(name,'mg'),.62,rng.uniform(.98,1.02),.14)
        elif w=='shell':
            if x<2: p('cannon',1.35,1,.4); put(fx,T,sub(1.6,44),.35)
            else: p('cannon',.6,1.1,.5)
        elif w=='boom': p('explosion',1.15*max(g,.5),1,.4); put(fx,T,sub(1.4,40),.25*max(g,.4))
        elif w=='toll': put(fx,T,bell(33,8),.8*max(g,.6),0,fwet,.9); p('toll',.6*max(g,.5),.8,.8)
        elif w=='clang': p('toll',.55,1.6,.6)
        elif w=='stomp':
            if T-last.get(w,-9)<.12: continue
            last[w]=T; p('stomp',1.0*max(g,.45),.8,.5); put(fx,T,sub(1.1,46),.75*max(g,.4))
        elif w=='hit': p('hull_hit',1.1,1,.4); put(fx,T,sub(.9,60),.5); p('scrape',.3,.8)
        elif w=='beam': p('beam',.9,.9,.4)
        elif w=='enemy_die': p('scream',.30*max(g,.4),rng.uniform(.9,1.15))
        elif w in('scream','howl'): p(w,.9,.85 if w=='scream' else 1,.6)
        elif w in('chitter','growl','bang','breech'): p(w,.7,1,.4)
        elif w=='hurt' and T-last.get(w,-9)>.2: last[w]=T; p('ricochet',.18)
# ------------------------------------------------ voices
for t,k,g in V:
    x=rd(S+'voz/'+k+'.wav'); x=filt(x,85,'high'); x=x/np.sqrt(np.mean(x[np.abs(x)>.02]**2))*.17
    put(vo,t,np.tanh(x*1.5)/1.2,g*1.0,0,vwet,.16 if t>12 else .35)
# ------------------------------------------------ rooms, ducking, master
def hall(d,dec,cut):
    t=tt(d); ir=np.stack([filt(rng.normal(size=len(t)),cut)*np.exp(-t*dec) for _ in(0,1)],1); ir[:int(.018*SR)]=0; return ir/np.sqrt((ir**2).sum(0))
def rev(b,ir): return np.stack([fftconvolve(b[:,c],ir[:,c])[:N] for c in(0,1)],1)
mus+=rev(wet,hall(3.6,1.9,4200))*.55; fx+=rev(fwet,hall(3.0,2.2,3000))*.5; vo+=rev(vwet,hall(1.4,5,3500))*.7
e=np.abs(vo).max(1); w=int(.05*SR); e=np.convolve(e,np.ones(w)/w,'same'); e=np.convolve(np.minimum(e*9,1),np.ones(int(.18*SR))/int(.18*SR),'same')
def hush(a,b,f=.03):  # hard silences
    g=np.ones(N); i,j=int(a*SR),int(b*SR); k=int(f*SR); g[i:j]=0; g[i-k:i]=np.linspace(1,0,k); return g[:,None]
g=hush(47.15,47.98)*hush(86.45,86.98,.25)
mus*=(1-.68*e)[:,None]*g; fx*=(1-.62*e)[:,None]*g
m=mus*.80+fx*.85+vo*1.65
m=np.stack([filt(m[:,c],28,'high') for c in(0,1)],1)
# glue: slow compressor then soft clip
l=np.sqrt(np.convolve((m**2).mean(1),np.ones(8820)/8820,'same'))+1e-4
m*=(np.minimum(1,(.20/l)**.45))[:,None]
m=np.tanh(m*1.35)*.93
f=np.ones(N); k=int(.8*SR); f[-k:]=np.linspace(1,0,k); m*=f[:,None]
w=wave.open(S+'mix.wav','wb'); w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((m*32767).astype(np.int16).tobytes()); w.close()
r=lambda a,b:round(20*np.log10(np.sqrt((m[int(a*SR):int(b*SR)]**2).mean())+1e-6),1)
print('peak',round(np.abs(m).max(),2)); print({f'{a}-{b}':r(a,b) for a,b in((0,3),(3,12),(12,22),(24,31),(33,41),(41,47),(47.2,47.9),(48,60),(62,67),(67,78),(78,84),(84,86),(87,93),(93,100))})
i=lambda b,t,d:round(20*np.log10(np.sqrt((b[int(t*SR):int((t+d)*SR)]**2).mean())+1e-6),1)
print('voice vs rest dB',{k:round(i(vo*1.65,t,1)-i(mus*.8+fx*.85,t,1),1) for t,k,_ in V})
