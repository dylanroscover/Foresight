"""Independent bounded history of the original forecast probabilities for a live listener."""
import numpy as np

class EstimateHistory:
    def __init__(self,weights):
        self.choice=int(weights['choice'].item())
        self.proj=[(weights[f'proj.{i}.weight'].T.copy(),weights[f'proj.{i}.bias']) for i in (0,2,4)]
        self.memory=np.zeros((241,5,4),'f')
        self.features=np.zeros((8,5,4,54),'f')
        self.stats=np.zeros((64,5,4,5),'f')
        ids=np.indices((8,5,4))
        for i,(s,j) in enumerate(((8,12),(5,20),(4,25))):
            self.features[...,j:j+s]=np.eye(s)[ids[i]]
        t=np.arange(8)
        lead=np.array([14,34,59,109,209])
        delay=7 if self.choice==2 else 0
        loc=232+t[:,None]+np.arange(-4,4)
        self.near=np.minimum(240,loc)
        past=232+t[:,None,None,None]+lead[None,:,None,None]-lead[None,None,:,None]+np.array([-2,0,2])-delay
        self.older=np.where(lead[:,None,None]<lead[None,:,None],past,240)
        self.mature=232+np.arange(-11,-3)[:,None]-lead[None,:]-delay
        self.lanes=np.arange(5)
        assert self.mature.min()>=0 and self.older.min()>=0 and self.older.max()==240

    def update(self,prob,heard):
        self.memory[:232]=self.memory[8:240]
        self.memory[232:240]=prob
        f=self.features
        f[...,:8]=self.memory[self.near].transpose(0,2,3,1)
        f[...,8:12]=prob[:,:,None]
        if self.choice:
            a=self.memory[self.older,self.lanes[:,None]]
            f[...,29:44]=a.transpose(0,1,4,2,3).reshape(8,5,4,15)
            self.stats[:-1]=self.stats[1:]
            x=self.memory[self.mature,self.lanes]
            y=heard[:,None]
            s=self.stats[-1]
            s[...,0]=x.sum(0)
            s[...,1]=y.sum(0)
            s[...,2]=(x*y).sum(0)
            s[...,3]=(x*x).sum(0)
            s[...,4]=(y*y).sum(0)
            f[...,44:49]=self.stats[-16:].sum(0)*(4./128)
            f[...,49:]=self.stats.sum(0)*(4./512)
        return f

    def apply(self,prob,heard):
        x=self.update(prob,heard).reshape(160,54)
        for w,b in self.proj[:2]:
            x=x@w+b
            x/=1.+np.exp(-x)
        w,b=self.proj[2]
        delta=2.*np.tanh((x@w+b).reshape(8,5,4)*.5)
        delta[:,:2,3]=0.
        gain=np.exp(delta)
        return prob*gain/(1.+prob*(gain-1.))
