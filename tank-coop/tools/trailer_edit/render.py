import sys,hashlib,subprocess,os
n,i,what=int(sys.argv[1]),int(sys.argv[2]),sys.argv[3]
sys.argv=['x']; exec(open('/tmp/claude-0/s/462489978673/scratchpad/voz/check.py').read().split("if __name__")[0])
if what=='trailer':
    sys.path.insert(0,'/tmp/claude-0/s/462489978673/scratchpad/tools'); from tlines import L as T; jobs=[(w,t,f'/tmp/claude-0/s/462489978673/scratchpad/trailer/voz/{k}.wav') for k,w,t in T]
else: jobs=[(w,t,os.path.join(m.OUT,hashlib.md5(f"{w}|{t}".encode()).hexdigest()[:10]+'.ogg')) for w,t in m.lines()]
for w,t,f in jobs[i::n]:
    if what=='game' and os.path.exists(f) and os.path.getmtime(f)>os.path.getmtime(m.__file__): continue
    b=(-1,None,'')
    for k in range(4):
        x=m.act(w,t); h=hear(x,m.SR); s=score(t,h)
        if s>b[0]: b=(s,x,h)
        if s>.86: break
    x=b[1]; c=['-c:a','libvorbis','-q:a','2'] if f.endswith('ogg') else []
    subprocess.run(['ffmpeg','-y','-loglevel','error','-f','s16le','-ar',str(m.SR),'-ac','1','-i','-',*c,f],input=(x*32000).astype(np.int16).tobytes(),check=True)
    print(f"{b[0]:.2f} {len(x)/m.SR:.2f}s {w} {t} -> {b[2]}",flush=True)
print('SHARD DONE',flush=True)
