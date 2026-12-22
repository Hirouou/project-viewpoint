"""Grade, titles, subtitles and edit. cut.py <part> <parts> [stillsecond,...]"""
import sys,os,subprocess,numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from edl import *
S='/tmp/claude-0/s/462489978673/scratchpad/trailer/'; R='/home/user/project-viewpoint/tank-coop/'
W,H=1920,804; F=24
STEN=R+'fonts/BlackOpsOne.ttf'; MONO=R+'fonts/VT323.ttf'
SUB={'r1':'Aqui é o Farol. Se ainda tem alguém vivo aí fora, responde.','c1':'Somos quatro. Um tanque velho, e carvão pra uma noite.','f1':'Fornalha acesa, capitão.','c2':'Então anda, Beto.','a1':'Capitão. Tô escutando alguma coisa.','c3':'Desliga o motor.','c4':'Contato! Contato na frente!','m1':'Tão subindo no tanque!','a2':'Acertou o casco! Desgraçados!','m2':'Aquilo não é um prédio.','a3':'Fogo!','a4':'Eu acertei! Por que ele não caiu?','c5':'Carrega! Carrega de novo!','r2':'Fornalha, sai daí! Sai daí agora!','c6':'Agora.','m3':'Alguém viu meu café?','f2':'Queimei.','m4':'O café?','f3':'A caneca.'}
import wave
def ln(k):
    w=wave.open(S+'voz/'+k+'.wav'); return w.getnframes()/w.getframerate()
SUBS=[(t,t+max(ln(k)+.25,.9),SUB[k]) for t,k,_ in V]; SUBS=[(a,min(b,SUBS[i+1][0]) if i+1<len(SUBS) else b,s) for i,(a,b,s) in enumerate(SUBS)]
yy,xx=np.mgrid[0:H,0:W].astype(np.float32); vig=1-.42*np.clip(((xx/W-.5)**2*1.5+(yy/H-.5)**2*1.7)*1.5,0,1)[...,None]
def spaced(txt,font,track):
    ws=[font.getlength(c)+track for c in txt]; w=int(sum(ws)-track)+8; a=font.getbbox('ÇQÁ'); m=Image.new('L',(w,a[3]+20)); d=ImageDraw.Draw(m); x=0
    for c,k in zip(txt,ws): d.text((x,0),c,font=font,fill=255); x+=k
    return m
rust=np.asarray(Image.open(R+'tex/'+[f for f in sorted(os.listdir(R+'tex')) if 'rust' in f and f.endswith('.png')][0]).convert('RGB').resize((512,512)),np.float32)/255
rng=np.random.default_rng(8); EM=[(rng.uniform(0,W),rng.uniform(0,1),rng.uniform(60,230),rng.uniform(1.2,4.2),rng.uniform(0,6),rng.uniform(.3,1)) for _ in range(150)]
def embers(t,amount=1.):
    im=Image.new('RGB',(W,H)); d=ImageDraw.Draw(im)
    for x,p,v,r,ph,b in EM[:int(150*amount)]:
        y=H-((p*H*1.3+t*v)%(H*1.3)); x2=x+38*np.sin(t*1.3+ph)+t*22; x2%=W; k=b*(.55+.45*np.sin(t*9+ph))*min(1,max(0,y/H+.25))
        d.ellipse((x2-r,y-r*1.5,x2+r,y+r*1.5),fill=(int(255*k),int(120*k),int(28*k)))
    return np.asarray(im,np.float32)/255
def fit(m,s):
    w,h=m.size; m2=m.resize((int(w*s),int(h*s)),Image.LANCZOS); o=Image.new('L',(W,H)); o.paste(m2,((W-m2.size[0])//2,(H-m2.size[1])//2)); return o
def lit(m,t,top=(1,.93,.80),bot=(1,.47,.12),rusty=.55):
    a=np.asarray(m,np.float32)[...,None]/255; k=np.clip((yy-H*.36)/(H*.28),0,1)[...,None]
    c=np.array(top)*(1-k)+np.array(bot)*k; tx=np.tile(rust,(H//512+1,W//512+1,1))[:H,:W].mean(2,keepdims=True); c=c*(1-rusty+rusty*np.clip(tx*2.4,0,1.25))
    return a*c
fT=ImageFont.truetype(STEN,236); fC=ImageFont.truetype(STEN,92); fS=ImageFont.truetype(MONO,44); fU=ImageFont.truetype(MONO,42)
mT=spaced('FORNALHA',fT,26); mS=spaced('MODO HISTÓRIA  ·  1 A 4 JOGADORES  ·  ANDROID',fS,7); CARD={}
def card(txt,t,d):
    if txt not in CARD: CARD[txt]=spaced(txt,fC,22)
    u=min(t/.10,1)*min((d-t)/.18,1); x=lit(fit(CARD[txt],1+.035*t/d),t,rusty=.4)*max(u,0)
    return x+embers(t+len(txt),.35)*.7*max(u,0)
def title(t):
    x=lit(fit(mT,1.10-.05*(1-np.exp(-t*1.2))),t)*min(1,t/.06)
    s=np.asarray(fit(mS,1),np.float32)/255; s=np.roll(s,205,0); x=x+s[...,None]*np.array([.92,.74,.5])*np.clip((t-2.0)/.7,0,1)
    x=x+embers(t)*.95+np.exp(-t*5)*np.array([1,.62,.3])*.9
    return x*np.clip((6-t)/.5,0,1)
def grade(c,streak=.55):
    """soft bloom, a horizontal lens streak, teal shadows against warm light, film toe"""
    im=Image.fromarray((np.clip(c,0,1)*255).astype(np.uint8)); c=np.minimum(c,.8)+np.clip(c-.8,0,1)*.25; s=im.resize((W//4,H//4),Image.BILINEAR)
    a=np.asarray(s,np.float32)/255; hi=np.clip(a-.62,0,1)*2.2; hi=Image.fromarray((np.clip(hi,0,1)*255).astype(np.uint8))
    b=hi.filter(ImageFilter.GaussianBlur(9)); st=hi.resize((W//32,H//4),Image.BILINEAR).filter(ImageFilter.GaussianBlur((7,0.6))).resize((W,H),Image.BILINEAR)
    up=lambda i:np.asarray(i.resize((W,H),Image.BILINEAR),np.float32)/255
    g=1-(1-c)*(1-up(b)*.42)*(1-np.asarray(st,np.float32)/255*np.array([1,.72,.55])*streak*.6)
    l=(g*np.array([.3,.59,.11],np.float32)).sum(2,keepdims=True); k=np.clip(1-l*2.6,0,1)
    g=g*(1+k*np.array([-.07,.0,.07],np.float32)); g=np.clip(g,0,1); return (g*.55+g*g*(3-2*g)*.45)*vig
def shot_at(t):
    for a,n,d in E:
        if a<=t+1e-4<a+d: return a,n,d
    return E[-1]
def frame(i):
    t=i/F; a,n,d=shot_at(t); u=t-a
    if n=='black': c=np.zeros((H,W,3),np.float32)
    elif n[:2]=='T:': c=grade(card(n[2:],u,d),.8)
    elif n=='TITLE': c=grade(title(u),.9)
    else:
        k=min(int(round(u*F)),int(d*F)-1); f=S+f'full/{n}_{k:04d}.jpg'; im=Image.open(f).convert('RGB'); c=np.asarray(im,np.float32)/255
        if n in('camp','ana','stinger'): c=c*(1-.55*np.clip((c[...,2:]-c[...,:1])*5,0,1))  # keep the moonlit snow behind the fire
        c=grade(np.clip(c*(1.6 if n in('listen','load','hit','burn') else 1.35 if n in('furnace','levers','faces') else 1.28),0,1.6))
        if n in('city','giant','stinger'): c=c*np.clip(u/(1.2 if n!='giant' else .6),0,1)
        if n=='ana': c=c*np.clip((d-u)/.5,0,1)
        if n=='stinger': c=c*np.clip((d-u)/.8,0,1)
        if n=='last' and u>2.1: c=np.clip(c+np.array([1,.72,.42])*np.clip((u-2.1)/.34,0,1)**.7*1.1,0,1)
    if n=='black' and a==86.5: c=c+np.array([1,.72,.42])*max(0,1-u/.16)*.8
    r=np.random.default_rng(i); g=r.normal(size=(H//2,W//2)).astype(np.float32)
    c=c+np.repeat(np.repeat(g,2,0),2,1)[...,None]*.013
    out=Image.new('RGB',(1920,1080)); out.paste(Image.fromarray((np.clip(c,0,1)*255).astype(np.uint8)),(0,138))
    for x,y,s in SUBS:
        if x<=t<y:
            dr=ImageDraw.Draw(out); w=fU.getlength(s); dr.text(((1920-w)/2,986),s,font=fU,fill=(214,200,178))
    return out
if __name__=='__main__':
    if len(sys.argv)>3:
        ts=[float(x) for x in sys.argv[3].split(',')]; o=Image.new('RGB',(3*640,(len(ts)+2)//3*360))
        for j,x in enumerate(ts): o.paste(frame(int(x*F)).resize((640,360)),((j%3)*640,j//3*360))
        o.save(S+'stills.png'); sys.exit()
    p,n=int(sys.argv[1]),int(sys.argv[2]); T=int(TOTAL*F); a,b=T*p//n,T*(p+1)//n
    q=subprocess.Popen(['ffmpeg','-y','-loglevel','error','-f','rawvideo','-pix_fmt','rgb24','-s','1920x1080','-r','24','-i','-','-c:v','libx264','-preset','medium','-crf','21','-threads','1','-pix_fmt','yuv420p','-g','48',S+f'part{p}.mp4'],stdin=subprocess.PIPE)
    for i in range(a,b): q.stdin.write(frame(i).tobytes())
    q.stdin.close(); q.wait()
