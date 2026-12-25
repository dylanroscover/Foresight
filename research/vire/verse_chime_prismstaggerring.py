"""History-only online completion of the 180 second search. Pure numpy for TD."""
import numpy as np
class Span:
    def __init__(self):
        self.lag=np.arange(1,9001)
        self.steps=np.asarray([5,25,50,100,200])
        self.reject=self.lag<self.steps[:,None]+48
        self.obs=np.zeros((9280,4),'f')
        self.spectrum=np.zeros((9600,16),'f')
        self.packet=np.zeros((41,960,4),'f')
        self.ready=-1
        self.prior=np.zeros(16,'f')
        self.key=0
        self.recent=np.zeros((3,5,4),'f')
    def ingest(self,band):
        now=band.reshape(16,2).max(1).astype('f')
        val=(now-self.prior).clip(-63.,63.) if self.ready>=0 else np.zeros(16,'f')
        self.prior=now
        self.ready+=1
        self.spectrum[self.ready%9600]=val
        return val
    def request(self,j,serial):
        assert self.ready==j-1
        off=j%9600
        a=self.packet[:40].reshape(10,4,960,4).transpose(0,2,1,3)
        a[:]=np.roll(self.spectrum,-off,axis=0).reshape(10,960,4,4)
        self.packet[40,0,:]=[j,serial,0,0]
        return self.packet
    def finish(self,arr,j,serial):
        assert self.ready==j and arr.shape==(18,1000,4)
        assert np.all(arr[:,:,3]==serial)
        v=self.spectrum[j%9600]
        size=max(0,min(j-47,9000))
        if not size:
            self.memory=np.zeros((5,4,2),'f')
            self.memory[:,:,1]=-1.
            return self.memory
        earlier=self.spectrum[(j-self.lag[:size])%9600]
        partial=arr.reshape(2,9000,4)[:,:size,:3]
        num=partial[0]+np.einsum('ij,j->i',earlier,v)[:,None]
        den=partial[1]+(np.einsum('ij,ij->i',earlier,earlier)+np.dot(v,v))[:,None]
        a=num*np.array([.70,.80,.50],'f')/(den+8000.)
        value=a[:,0]+a[:,1]+a[:,2]-.000036*self.lag[:size].clip(max=1200).astype('f')
        scores=np.where(self.reject[:,:size],-10.,value[None,:])
        out=np.zeros((5,4,2),'f')
        for k in range(4):
            ix=scores.argmax(1)
            q=scores[np.arange(5),ix]
            out[:,k,0]=np.where(q< -1.,0,ix+1)
            out[:,k,1]=q.clip(-1.,1.)
            for row,t in enumerate(ix):scores[row,max(0,t-5):t+6]=-10.
        self.memory=out
        return out
    def predict(self,t,p,available,quiet,mute):
        # Consume a single detector column when it is 24 hops old. Do not read ahead.
        if t>=24:self.obs[(t-24)%len(self.obs)]=available
        lag=self.memory[...,0].astype(int)
        score=self.memory[...,1]
        row=t+self.steps[:,None]+9-lag
        ok=lag>0
        assert ((row+2<=t-24)|~ok).all()
        w=np.exp(11.*(score-score[:,:1]))*ok
        w=w/w.sum(1,keepdims=True).clip(1.e-6)
        ix=(row[:,:,None]+[-2,-1,0,1,2])%len(self.obs)
        z=(self.obs[ix]*np.array([.55,.88,1.,.88,.55],'f')[None,None,:,None]).max(2)
        support=(np.minimum(1.,z*1.24)*w[...,None]).sum(1)
        confidence=np.clip((score[:,:1]-.28)/.50,0.,1.)*.76
        cur=p+(support-p)*confidence
        a,b,c=self.recent
        issue=(c>=.56)&(c>=a)&(c>b)&(c>=cur)&(quiet<3)&(t>=3)
        if mute:issue[:,3]=False
        self.recent[:2]=self.recent[1:]
        self.recent[2]=cur
        return issue
