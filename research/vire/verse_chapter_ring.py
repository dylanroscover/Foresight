"""Bounded causal search over a ring of detector keys and their observed continuations."""
import numpy as np
if 'EstimateHistory' not in globals():
    from verse_verdict_ring import EstimateHistory

class ChapterHistory:
    def __init__(self,weights):
        self.base=EstimateHistory(weights)
        self.mode=int(weights['chapter'].item())
        self.features=np.zeros((8,5,4,82),'f')
        self.h=np.zeros((9256,4),'f')
        self.keys=np.zeros((9008,256),'f')
        self.norm=np.zeros(9008,'f')
        self.clock=-12
        self.taps=np.r_[np.arange(16),np.arange(20,256,5)]
        self.pos=9255-self.taps[None,:]+np.arange(-7,1)[:,None]
        self.ix=np.arange(-7,1)
        self.response=9255+4+np.array([14,34,59,109,209])[:,None]+np.arange(-2,10)
        self.delta=np.zeros(2,'i8')

    def query(self,lo,hi):
        c=self.clock
        s=max(255,c-hi)
        t=c-lo+1
        if s>=t:return 0
        q=self.keys[c%9008]
        n=self.norm[c%9008]
        if n<64:return 0
        lag=0
        top=0.
        while s<t:
            a=s%9008
            b=min(9008,a+t-s)
            norm=self.norm[a:b]
            score=np.einsum('ij,j->i',self.keys[a:b],q)
            score*=2.
            score/=n+norm
            score[norm<64]=0.
            k=score.argmax()
            if score[k]>top:
                top=score[k]
                lag=c-(s+k)
            s+=b-a
        return lag

    def apply(self,p,d):
        f=self.features
        f[...,:54]=self.base.update(p,d)
        f[...,5:8]=0.
        f[...,54:]=0.
        self.clock+=8
        self.h[:-8]=self.h[8:]
        self.h[-8:]=np.rint(d*8.)
        ix=(self.clock+self.ix)%9008
        recent=self.h[self.pos].reshape(8,256)
        self.keys[ix]=recent
        self.norm[ix]=np.einsum('ij,ij->i',recent,recent)
        self.delta[:]=self.query(240,960),self.query(961,9000) if self.mode else 0
        a=recent[-1].reshape(64,4)*.125
        for i,lag in enumerate(self.delta):
            if not lag:continue
            b=self.h[9255-lag-self.taps]*.125
            both=2.*a*b
            amp=a*a+b*b
            x=f[...,54+i*14:68+i*14]
            x[...,9]=both.sum()/max(.125,amp.sum())
            x[...,10]=both[:16].sum()/max(.125,amp[:16].sum())
            x[...,11]=both.sum(0)/np.maximum(.125,amp.sum(0))
            x[...,12]=(a.sum(0)+b.sum(0))*.0625
            x[...,13]=lag/9000.
            rows=self.h[self.response-lag+(9 if self.mode==2 and i==1 else 0)].transpose(1,0,2)*.125
            x[...,:5]=np.lib.stride_tricks.sliding_window_view(rows,5,axis=0)
            x[...,5:9]=rows[2:10,:,None,:]
        if not self.delta.any():return p.copy()
        v=f.reshape(160,82)
        w,b=self.base.proj[0]
        u=v[:,:54]@w[:54]+b
        both=np.vstack((u+v[:,54:]@w[54:],u))
        both/=1.+np.exp(-both)
        w,b=self.base.proj[1]
        v=both@w+b
        v/=1.+np.exp(-v)
        w,b=self.base.proj[2]
        ans=(v@w+b)[:,0]
        delta=4.*np.tanh(.25*(ans[:160]-ans[160:]).reshape(8,5,4))
        gain=np.exp(delta)
        return p*gain/(1.+p*(gain-1.))
