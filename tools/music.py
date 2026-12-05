# LANEBREAK procedural music: 32-bar dark synth loop (original, generated). numpy only.
import numpy as np, wave, sys
SR=32000; BPM=104; beat=60/BPM; bars=16; L=int(SR*beat*4*bars)
t=np.arange(L)/SR
out=np.zeros((L,2))
rng=np.random.default_rng(7)
def note(f): return 440*2**((f-69)/12)
# progression (minor): Am F C G  -> i VI III VII, 4 bars each... per bar
prog=[57,53,48,55]*4
def env(n,a,d):
    x=np.arange(n)/SR; e=np.minimum(1,x/a)*np.exp(-x/d); return e
bar=int(SR*beat*4)
for b,root in enumerate(prog):
    s=b*bar
    # pad: saw-ish chord, slow
    n=bar; x=np.arange(n)/SR
    for iv in (0,3 if root in(57,) else 4,7,12):
        iv=iv
        f=note(root+iv-12)
        w=sum(np.sin(2*np.pi*f*k*x+0.3*k)/k for k in range(1,6))*0.035
        e=np.minimum(1,x/0.4)*np.minimum(1,(n/SR-x)/0.3)
        out[s:s+n,0]+=w*e*(1.0 if iv%2 else 0.8); out[s:s+n,1]+=w*e*(0.8 if iv%2 else 1.0)
    # bass: 8th notes
    for k in range(8):
        p=s+int(k*beat/2*SR); m=int(beat/2*SR*0.9); xx=np.arange(m)/SR
        f=note(root-24+(12 if k in(3,7) else 0))
        w=np.tanh(2.5*np.sin(2*np.pi*f*xx))*0.16*env(m,0.005,0.18)
        out[p:p+m]+=w[:,None]
    # drums from bar 2 on
    if b>=2:
        for k in range(4):
            p=s+int(k*beat*SR); m=int(0.25*SR); xx=np.arange(m)/SR
            kick=np.sin(2*np.pi*(50+90*np.exp(-xx*30))*xx)*np.exp(-xx*9)*0.5
            out[p:p+m]+=kick[:,None]
            if k in(1,3):
                m2=int(0.18*SR); sn=rng.uniform(-1,1,m2)*np.exp(-np.arange(m2)/SR*22)*0.22
                out[p:p+m2]+=sn[:,None]
        for k in range(8):
            p=s+int((k+0.5)*beat/2*SR) if False else s+int(k*beat/2*SR)
            m=int(0.05*SR); hh=rng.uniform(-1,1,m)*np.exp(-np.arange(m)/SR*80)*0.05
            hh=np.diff(np.concatenate([[0],hh]))*3
            out[p:p+m,0]+=hh*0.8; out[p:p+m,1]+=hh
    # arp lead in second half
    if b>=8:
        arp=[0,7,12,15 if root==57 else 16,12,7]
        for k in range(16):
            p=s+int(k*beat/4*SR); m=int(beat/4*SR*0.8); xx=np.arange(m)/SR
            f=note(root+12+arp[k%len(arp)])
            w=(2*((f*xx)%1)-1)*0.04*env(m,0.003,0.09)
            out[p:p+m,0]+=w*(0.6+0.4*(k%2)); out[p:p+m,1]+=w*(1.0-0.4*(k%2))
# simple echo
d=int(beat*0.75*SR); out[d:]+=out[:-d]*0.25
out/=np.max(np.abs(out))*1.15
pcm=(out*32767).astype(np.int16)
with wave.open(sys.argv[1],'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())
print(L/SR,"s")
