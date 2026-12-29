# Makes every sound from scratch, so there is nothing to license.
import numpy as np, os
from scipy.signal import butter, sosfilt
from scipy.io import wavfile
R=44100; rng=np.random.default_rng(4); out=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','audio','')
def t(d): return np.arange(int(R*d))/R
def noise(d): return rng.standard_normal(int(R*d))
def bp(x,lo,hi,o=2): return sosfilt(butter(o,[lo/(R/2),min(hi,R/2-200)/(R/2)],'band',output='sos'),x)
def lp(x,f,o=2): return sosfilt(butter(o,f/(R/2),output='sos'),x)
def hp(x,f,o=2): return sosfilt(butter(o,f/(R/2),'high',output='sos'),x)
def env(n,a,d,p=1.0):
    x=np.arange(n)/R; return np.minimum(1,x/max(a,1e-4))*np.exp(-np.maximum(0,x-a)/d)**p
def sweep(d,f0,f1,k=1.0):
    x=t(d); f=f1+(f0-f1)*np.exp(-x/d*4*k); return np.sin(2*np.pi*np.cumsum(f)/R)
def room(x,wet=.25,size=1.0,tail=.9):
    n=int(R*tail*size); ir=rng.standard_normal(n)*np.exp(-np.arange(n)/R/(tail*size*.22)); ir=lp(ir,4200); ir/=np.sqrt((ir**2).sum())
    y=np.concatenate([x,np.zeros(n)]); L=len(y)+n; w=np.fft.irfft(np.fft.rfft(y,L)*np.fft.rfft(ir,L),L)[:len(y)]
    return y+w*wet
def save(n,x,peak=.8,fade=.01):
    x=np.asarray(x,float); x=x-x.mean(); x=np.tanh(x/np.abs(x).max()*1.25); x=x/np.abs(x).max()*peak
    k=int(R*fade); 
    if k: x[-k:]*=np.linspace(1,0,k)
    wavfile.write(out+n+'.wav',R,(x*32767).astype(np.int16)); print(n,round(len(x)/R,2))
d=.42; x=sweep(d,150,62)*env(int(R*d),.004,.10)+.35*bp(noise(d),300,1400)*env(int(R*d),.03,.06); x+=.25*np.sin(2*np.pi*523*t(d))*env(int(R*d),.01,.09); save('gather',room(x,.2,.6,.5))
# The hiss lasts exactly as long as the danger window: 0.17 s, then stops.
d=.17; n=int(R*d); e=np.minimum(1,np.arange(n)/R/.004)*np.minimum(1,(n-np.arange(n))/R/.012); x=hp(noise(d),3800)*e*np.linspace(1,.55,n)+.35*sweep(d,2600,1500)*e; save('chill',x,.55,0)
d=.06; save('chill_done',(np.sin(2*np.pi*2093*t(d))+.5*np.sin(2*np.pi*3136*t(d)))*env(int(R*d),.001,.018),.28)
d=.6; x=bp(noise(d),500,5200)*env(int(R*d),.012,.09)+.9*sweep(d,240,70)*env(int(R*d),.01,.13)+.3*lp(noise(d),900)*env(int(R*d),.05,.2); save('kindle',room(x,.2,.6,.5))
d=.5; x=sum(a*np.sin(2*np.pi*f*t(d))*np.exp(-t(d)/k) for f,a,k in [(1318,1,.09),(1975,.6,.07),(2637,.45,.05),(3951,.3,.035),(659,.4,.06)]); x[:300]+=noise(300/R)[:300]*.8; save('shell',room(x,.25,.7,.6),.5)
d=.55; e=np.sin(np.pi*np.clip(t(d)/d,0,1))**1.4; x=bp(noise(d),120,900)*e+.5*bp(noise(d),900,2600)*e**2; x+=.5*sweep(d,95,55)*e; save('push',x,.6)
d=.4; x=sum(np.sin(2*np.pi*f*t(d))*env(int(R*d),.002,.08)*(t(d)>=o) for f,o in [(880,0),(1174,.035),(1568,.07)]); x+=.4*hp(noise(d),3000)*env(int(R*d),.001,.03); save('split',room(x,.25,.6,.5),.45)
d=.7; e=np.minimum(1,t(d)/.03)*np.exp(-t(d)/.2); x=bp(noise(d),180,2400)*e+.7*sweep(d,190,80)*e; save('throw',room(x,.25,.8,.6),.7)
for name,sz in [('boom_small',.55),('boom_big',1.25)]:
    d=.9+sz*.7; n=int(R*d); x=1.5*sweep(d,120/sz**.4,30,1.6)*env(n,.003,.22*sz+.05)+1.0*lp(noise(d),1100/sz**.3)*env(n,.002,.16*sz+.04)+.45*bp(noise(d),1200,6000)*env(n,.001,.045)
    c=(rng.random(n)<14/R*sz)*rng.random(n)*1.5; x+=bp(np.convolve(c,np.exp(-np.arange(400)/60),'same'),900,5000)*np.exp(-t(d)/.5); save(name,room(x,.4,1.3,1.2),.95)
d=.35; x=sum(a*np.sin(2*np.pi*f*t(d))*np.exp(-t(d)/k) for f,a,k in [(1700,.6,.03),(2900,.5,.025),(4300,.4,.02)])+hp(noise(d),2500)*env(int(R*d),.001,.03)*1.2; save('crack',room(x,.25,.6,.5),.6)
d=.45; x=bp(noise(d),300,1800)*env(int(R*d),.02,.12)*np.linspace(1,.4,int(R*d)); save('fizzle',x,.4)
d=.3; x=(np.sin(2*np.pi*420*t(d))+.6*np.sin(2*np.pi*633*t(d))+.4*np.sin(2*np.pi*1011*t(d)))*env(int(R*d),.001,.07); save('clank',room(x,.2,.6,.5),.35)
d=.5; x=sum(a*np.sin(2*np.pi*f*t(d))*np.exp(-t(d)/k)*(t(d)>=o) for f,a,k,o in [(2093,.8,.10,0),(2794,.7,.09,.03),(3520,.6,.08,.06),(4699,.4,.06,.09)])+.7*hp(noise(d),4500)*env(int(R*d),.01,.09); save('freeze',room(x,.3,.8,.7),.5)
d=.45; b=np.sign(np.sin(2*np.pi*np.cumsum(70+55*rng.random(int(R*d)))/R))*(.4+.6*(vn:=np.repeat(rng.random(int(R*d)//220+1),220)[:int(R*d)])); x=bp(b,300,6500)*env(int(R*d),.004,.13)+.4*sweep(d,300,900)*env(int(R*d),.01,.12); save('charge',room(x,.2,.6,.5),.55)
d=.6; n=int(R*d); g=np.repeat(rng.random(n//130+1),130)[:n]; x=hp(noise(d),1200)*env(n,.0005,.05)*1.4+bp(np.sign(np.sin(2*np.pi*np.cumsum(95+240*g)/R))*g,250,7000)*env(n,.001,.12)+.6*sweep(d,900,90,2)*env(n,.001,.08); save('zap',room(x,.35,1.1,.9),.8)
d=.34; x=sum(a*np.sin(2*np.pi*f*t(d))*np.exp(-t(d)/k) for f,a,k in [(587,1,.08),(1174,.5,.05),(1761,.22,.03)])*np.minimum(1,t(d)/.003)+.18*hp(noise(d),3500)*env(int(R*d),.001,.015); save('rune',room(x,.28,.7,.6),.42)
d=.45; x=sum(a*np.sin(2*np.pi*f*t(d))*np.exp(-t(d)/k) for f,a,k in [(147,1,.12),(220,.7,.10),(441,.35,.06)])*np.minimum(1,t(d)/.004)+.5*lp(noise(d),500)*env(int(R*d),.002,.05); save('brace',room(x,.2,.6,.5),.6)
d=.6; e=np.sin(np.pi*np.clip(t(d)/d,0,1))**1.2; m=.5+.5*np.sin(2*np.pi*np.cumsum(5+14*t(d))/R); x=bp(noise(d),350,2600)*e*(.35+.65*m)+.3*sweep(d,180,340)*e; save('whoosh',room(x,.2,.7,.5),.55)
d=.38; e=np.minimum(1,t(d)/.02)*np.exp(-t(d)/.11); x=bp(noise(d),500,4200)*e+.4*sweep(d,260,120)*e; save('dash',room(x,.15,.6,.4),.5)
d=1.0; n=int(R*d); x=hp(noise(d),2600)*env(n,.001,.07)+.6*sweep(d,160,55,1.6)*env(n,.002,.16)
for f0 in rng.uniform(1800,5200,14):
    o=int(rng.uniform(.0,.35)*R); k=rng.uniform(.03,.10); y=np.sin(2*np.pi*f0*t(d))*np.exp(-t(d)/k)*rng.uniform(.12,.4); x[o:]+=y[:n-o]
save('burst_ice',room(x,.35,1.1,1.0),.75)
d=1.3; n=int(R*d); x=bp(noise(d),700,7500)*env(n,.01,.32)+.9*sweep(d,95,40)*env(n,.004,.18)+.6*lp(noise(d),500)*env(n,.004,.2); save('burst_steam',room(x,.3,1.1,1.0),.8)
d=.22; x=sum(a*np.sin(2*np.pi*f*t(d))*np.exp(-t(d)/k) for f,a,k in [(760,1,.035),(1420,.6,.025),(2300,.3,.018)]); save('bounce',room(x,.25,.6,.4),.4)
d=.9; n=int(R*d); x=bp(noise(d),500,5200)*env(n,.004,.10)+.5*bp(noise(d),200,1400)*env(n,.03,.18)
for f0 in rng.uniform(500,1500,16):
    o=int(rng.uniform(.03,.5)*R); k=rng.uniform(.02,.05); q=np.sin(2*np.pi*np.cumsum(f0*(1+1.6*t(d)/.08*np.exp(-t(d)/.08)))/R)*np.exp(-t(d)/k)*rng.uniform(.2,.6); x[o:]+=q[:n-o]
save('splash',room(x,.3,.9,.7),.6)
d=2.4; n=int(R*d); e=env(n,.01,.55); x=lp(noise(d),190)*e*(.6+.4*np.sin(2*np.pi*np.cumsum(3+4*rng.random(n))/R))*5+hp(noise(d),1500)*env(n,.0005,.06)*.9+.8*sweep(d,120,38)*env(n,.004,.3); save('thunder',room(x,.45,1.5,1.4),.85)
d=1.0; n=int(R*d); g=np.repeat(rng.random(n//90+1),90)[:n]; x=.8*sweep(d,150,42)*env(n,.002,.2)+bp(noise(d),700,6000)*env(n,.002,.16)+.6*np.sin(2*np.pi*np.cumsum(520+900*g)/R)*env(n,.002,.14); save('burst_plasma',room(x,.35,1.1,1.0),.85)
# Loops: whole cycles so the ends join.
d=3.0; n=int(R*d); X=np.fft.rfft(noise(d)); f=np.fft.rfftfreq(n,1/R); X*=np.exp(-((np.log(np.maximum(f,1)/420))/.75)**2); w=np.fft.irfft(X,n); w*=1+.55*np.sin(2*np.pi*t(d)*3)+.25*np.sin(2*np.pi*t(d)*7+1); save('whirl',w,.6,0)
d=2.0; x=t(d); h=sum(a*np.sin(2*np.pi*f*x+p) for f,a,p in [(110,1,0),(110.5,.8,1),(165,.5,2),(220,.35,.5),(330,.12,1.2)]); h*=1+.12*np.sin(2*np.pi*4*x); save('hum',h,.5,0)
d=1.6; n=int(R*d); c=np.zeros(n); 
for k in rng.integers(0,n-900,70): c[k:k+500]+=np.exp(-np.arange(500)/rng.uniform(25,90))*rng.uniform(.2,1)*rng.standard_normal(500)
save('crackle',hp(c,900),.6,0)
d=8.0; n=int(R*d); X=np.fft.rfft(noise(d)); f=np.fft.rfftfreq(n,1/R); X*=1/(1+(f/170)**2)*np.minimum(1,f/40); w=np.fft.irfft(X,n); w*=1+.45*np.sin(2*np.pi*t(d)/8*1)+.25*np.sin(2*np.pi*t(d)/8*3); save('hall_wind',w,.5,0)
