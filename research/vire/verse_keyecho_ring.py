"""Streaming memory of mature detections and original estimates. No future or track reference."""
import numpy as np
if 'EstimateHistory' not in globals():
    from verse_verdict_ring import EstimateHistory

class KeyEchoHistory:
    def __init__(self,weights):
        self.base=EstimateHistory(weights)
        self.mode=int(weights['keyecho'].item())
        self.outcomes=np.zeros((925,4),'f')
        self.estimates=np.zeros((936,5,4),'f')
        self.features=np.empty((8,5,4,102),'f')
        self.age=0
        self.leads=np.array([14,34,59,109,209])
        self.taps=np.arange(8)[:,None]+np.arange(-2,3)
        self.lags=self.leads[:,None,None]+13+np.arange(640).reshape(4,160)
        self.lanes=np.arange(5)[:,None,None]

    def apply(self,prob,heard):
        self.features[...,:54]=self.base.update(prob,heard)
        self.outcomes[:-8]=self.outcomes[8:]
        self.outcomes[-8:]=heard
        self.estimates[:-8]=self.estimates[8:]
        self.estimates[-8:]=prob
        r=np.rint(4.*self.outcomes)
        energy=np.empty(926,'f')
        energy[0]=0.
        np.cumsum(np.einsum('ij,ij->i',r,r),out=energy[1:])
        w=energy[64:]-energy[:-64]
        slices=np.lib.stride_tricks.sliding_window_view(r.ravel(),256)[::4]
        dist=w+w[-1]-2.*np.einsum('ij,j->i',slices,slices[-1])
        if self.mode:
            key=np.rint(4.*self.estimates[-877:]).reshape(877,20)
            norm=np.empty(878,'f')
            norm[0]=0.
            np.cumsum(np.einsum('ij,ij->i',key,key),out=norm[1:])
            q=norm[16:]-norm[:-16]
            windows=np.lib.stride_tricks.sliding_window_view(key.ravel(),320)[::20]
            prediction=(q+q[-1]-2.*np.einsum('ij,j->i',windows,windows[-1]))*.75
            dist=.5*(dist+prediction) if self.mode==1 else prediction
        loss=dist[861-self.lags]
        loss[self.lags+67>self.age]=1.e6
        self.age=min(self.age+8,928)
        idx=loss.argmin(-1)
        best=np.take_along_axis(loss,idx[...,None],axis=2)[...,0]
        valid=best<1.e6
        lag=self.lags[:,:,0]+idx
        c=928-lag[None,:,:,None]+self.taps[:,None,None,:]
        a=self.outcomes[c+self.leads[:,None,None]]
        b=self.estimates[c,self.lanes]
        f=self.features[...,54:].reshape(8,5,4,4,12)
        f[...,:5]=a.transpose(0,1,4,2,3)
        f[...,5:10]=b.transpose(0,1,4,2,3)
        f[...,10]=1.
        f[...,11]=(1./(1.+best/128.))[:,None,:]
        f*=valid[:,None,:,None]
        x=self.features.reshape(160,102)
        for w,b in self.base.proj[:2]:
            x=x@w+b
            x/=1.+np.exp(-x)
        w,b=self.base.proj[2]
        delta=2.*np.tanh((x@w+b).reshape(8,5,4)*.5)
        delta[:,:2,3]=0.
        gain=np.exp(delta)
        return prob*gain/(1.+prob*(gain-1.))
