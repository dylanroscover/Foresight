"""Online version of persistent per-instrument recurrence. Base ring supplied by the isolated runner.
Every observation arrives 24 columns after its detector timestamp. Historical matches expire only after use.
"""
import numpy as np
class Persistent(Span):
    def __init__(self):
        super().__init__()
        self.previous=[]
        self.smooth=np.zeros_like(self.obs)
        self.offsets=np.arange(80)
        self.taper=np.array([.55,.88,1.,.88,.55],'f')[None,None,:,None]
    def measure(self,t):
        lag=self.memory[...,0].astype(int)
        sim=self.memory[...,1]
        streak=np.ones(lag.shape,'f')
        for old in self.previous:streak+=(np.abs(lag[...,None]-old[:,None,:])<=1).any(-1)
        self.previous=[lag]+self.previous[:2]
        a=t-24-self.offsets
        b=a[None,None,:]-lag[...,None]
        valid=(b>=0)&(lag[...,None]>0)
        x=self.smooth[a%len(self.smooth)]*valid[...,None]
        y=self.smooth[b%len(self.smooth)]*valid[...,None]
        dice=2.*(x*y).sum(-2)/((x*x+y*y).sum(-2)+1.5)
        q=np.clip((dice-.2)/.55,0.,1.)*(streak[...,None]*.25)
        w=np.exp(11.*(sim-sim[:,:1]))*(lag>0)
        weights=(w/w.sum(-1,keepdims=True).clip(1.e-6))[...,None]
        mass=q*weights
        self.mass=mass*q.max(1,keepdims=True)/mass.sum(1,keepdims=True).clip(1.e-6)
        self.confidence=np.clip((sim[:,:1]-.28)/.50,0.,1.)*.76
        self.row=self.steps[:,None]+9-lag
        assert ((self.row+2<=-24)|(lag==0)).all()
    def predict(self,t,p,available,quiet,mute):
        assert self.ready==t
        if t>=24:
            i=(t-24)%len(self.obs)
            self.obs[i]=available
            self.smooth[i]=np.maximum(np.maximum(available,.70*self.obs[i-1]),.40*self.obs[i-2])
        if t%8==0:self.measure(t)
        ix=(t+self.row[...,None]+[-2,-1,0,1,2])%len(self.obs)
        z=np.minimum(1.,1.24*(self.obs[ix]*self.taper).max(2))
        cur=(p+self.confidence*(self.mass*(z-p[:,None,:])).sum(1)).clip(0.,1.)
        a,b,c=self.recent
        issue=(c>=.56)&(c>=a)&(c>b)&(c>=cur)&(quiet<3)&(t>=3)
        if mute:issue[:,3]=False
        self.recent[:2]=self.recent[1:]
        self.recent[2]=cur
        return issue
