"""First causal beat lock for live monitoring. Feed one immutable mature row at a time,
17 hops after its timestamp. Input is elapsed drum activity only. No song, label, BPM,
forecast, model choice or horizon is used to decide when to start measuring.
Once locked all subsequent material counts, including changes and silence.
"""
from collections import deque
import numpy as np
class BeatLock:
    def __init__(self):
        self.rows=deque(maxlen=400)
        self.peaks=deque(maxlen=3)
        self.count=0
        self.lock=None
    @staticmethod
    def estimate(a):
        # Retain local kit attacks, limit dense background and smooth by 20 ms.
        d=np.maximum(0,a-.16)
        hot=np.zeros_like(d)
        hot[1:-1]=d[1:-1]*((d[1:-1]>d[:-2])&(d[1:-1]>=d[2:]))
        signal=hot.max(1)
        x=np.convolve(signal,[.17,.55,1.,.55,.17],mode='same')
        if x@x<1.e-7:return None
        # A beat and its double should both repeat. Timbre may alternate.
        ac=np.correlate(x,x,'full')[len(x)-1:]/(x@x)
        p=np.arange(17,44)
        v=.52*ac[p]+.32*ac[2*p]+.16*ac[3*p]
        j=int(v.argmax())
        if v[j]<.22:return None
        # Local interpolation of the period over three lags.
        p0=p[j]
        f=np.arange(p0-.75,p0+.76,.125)
        y=np.arange(8)
        delays=np.arange(p0+1)
        at=len(x)-1-delays[:,None,None]-f[None,:,None]*y
        near=np.interp(at,np.arange(len(x)),x)
        # At least six of the last eight pulses have an attack within two hops.
        support=np.maximum.reduce([signal[(np.rint(at).astype(int)+k).clip(0,len(x)-1)] for k in (-2,-1,0,1,2)])
        valid=(support>=.12).sum(2)
        quality=near.sum(2)+.25*valid
        i,k=np.unravel_index(quality.argmax(),quality.shape)
        if valid[i,k]<6:return None
        return float(f[k]),float(i),float(v[j]),int(valid[i,k])
    def step(self,row):
        if self.lock is not None:return self.lock
        self.rows.append(np.asarray(row[:3],dtype='f').copy())
        self.count+=1
        if self.count<400 or (self.count-400)%40:return None
        estimate=self.estimate(np.asarray(self.rows))
        if estimate is None:
            self.peaks.clear()
            return None
        period,age,confidence,support=estimate
        self.peaks.append((period,self.count-1-age,confidence,support))
        if len(self.peaks)<3:return None
        periods,phase,power,votes=map(np.asarray,zip(*self.peaks))
        center=np.median(periods)
        drift=np.max(np.abs((phase-phase[-1]+center/2)%center-center/2))
        if np.ptp(periods)<=center*.04 and drift<=3.:
            self.lock=dict(tick=self.count-1+17,period=float(center),min_support=int(votes.min()),min_score=float(power.min()),drift=float(drift))
        return self.lock
