#!/usr/bin/env python3
# Makes Shared/Audio/fireworks.mp3 from scratch (noise and filters only, no samples): bangs, rumbles and crackle, about 100 seconds.
import numpy as np, subprocess, sys
R=44100; rng=np.random.default_rng(2027)
def lp(x,f,order=1):                                  # low pass through the FFT, order = steepness
    F=np.fft.rfft(x); k=np.fft.rfftfreq(len(x),1/R); return np.fft.irfft(F/(1+(k/f)**(2*order)),len(x))
def hp(x,f): return x-lp(x,f,2)
def pink(n):                                          # noise that falls off toward the high end
    F=np.fft.rfft(rng.normal(size=n)); k=np.fft.rfftfreq(n,1/R); y=np.fft.irfft(F/np.sqrt(1+(k/60)**1.5),n); return y/y.std()
def bang(size):
    n=int(R*(2.2+size)); t=np.arange(n)/R; e=pink(n); y=np.zeros(n)
    for f,rate,g in ((9000,60,.22),(3500,30,.3),(1400,14,.45),(500,8-3*size,.75),(200,3.2-size,.8)):   # high parts die first
        y+=lp(e,f,3)*np.exp(-t*rate)*g
    y+=np.sin(2*np.pi*(46*t+22*(1-np.exp(-t*16))/16))*np.exp(-t*7)*.8
    return y+lp(pink(n),220,3)*np.exp(-t*1.5)*.28*(1-np.exp(-t*9))   # echo between buildings
def crackle(sec,rate):
    n=int(R*sec); y=np.zeros(n)
    for _ in range(int(sec*rate)):
        i=int(n*rng.beta(1.6,2.6)); m=int(R*rng.uniform(.002,.007)); m=min(m,n-i); y[i:i+m]+=rng.normal(size=m)*np.exp(-np.arange(m)/m*5)*rng.uniform(.03,.14)
    return lp(hp(y,1200),6500,1)
L=int(R*float(sys.argv[2])) if len(sys.argv)>2 else R*100
out=np.zeros((L,2)); d=lambda x,ms:np.concatenate([np.zeros(int(R*ms/1000)),x])
def put(y,at,pan,g,far):
    if far: y=lp(y,1100,2)
    for c,(gain,ms) in enumerate(((np.cos(pan),14*pan),(np.sin(pan),14*(np.pi/2-pan)))):
        s=d(y,ms); j=min(len(s),L-at)
        if j>0: out[at:at+j,c]+=s[:j]*gain*g
t=0.
while t<L/R-3:
    s=rng.uniform(0,1); far=rng.random()<.4
    put(bang(s),int(t*R),rng.uniform(.3,1.27),rng.uniform(.35,.95),far)
    if rng.random()<.5: put(crackle(rng.uniform(.9,2.2),rng.uniform(60,170)),int((t+rng.uniform(.15,.5))*R),rng.uniform(.4,1.17),rng.uniform(.35,.8),False)
    t+=rng.exponential(.42)+.06
out=np.tanh(out*.8); out/=abs(out).max()/.25
subprocess.run(['ffmpeg','-y','-v','error','-f','s16le','-ar',str(R),'-ac','2','-i','-','-map_metadata','-1','-fflags','+bitexact','-metadata','title=Fireworks','-metadata','artist=Blaine Miller','-b:a','160k',sys.argv[1]],input=(out*32767).astype('<i2').tobytes(),check=True)
