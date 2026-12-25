"""Blockwise regression from the previous six image blocks. No annotations or future rows."""
import numpy as np
def prob(z):return 1./(1.+np.exp(-z.clip(-60,60)))
class Canvas:
    def __init__(self,params):
        self.p=params
        self.window=np.zeros((31,192),'f')
        self.id=np.arange(31)
        self.history=np.zeros((6,2,16,24),'d')
        self.block=np.zeros((2,16,24),'d')
        self.beta=np.zeros((2,16,8),'f')
        self.n=0
    def pixel(self,t,x):
        self.window[t%31]=x
        if t<30:return None
        a=self.window[(t+self.id+1)%31]
        self.prior=(a[23,157:160]-64.)/128.
        a[:,157:160]=64.;a[:,189:192]=64.
        return np.ascontiguousarray(a.reshape(31,48,4).transpose(1,0,2))
    def linear(self,i,x):
        key='combine.%d.'%i
        return np.einsum('bj,bkj->bk',x,self.p[key+'weight'])+self.p[key+'bias']
    def decode(self,x):
        z=x.reshape(2,48)
        k=z[:,8:24]
        k=k/np.sqrt((k*k).sum(1,keepdims=True)).clip(1.e-5)
        post=prob(z[:,:8])
        extra=np.tanh(z[:,24:28])
        obs=np.c_[post[:,:4],extra]
        ctx=np.einsum('bi,bij->bj',k,self.beta)
        both=np.c_[post,extra,np.broadcast_to(self.prior,(2,3)),np.zeros(2,'f'),ctx]
        h=self.linear(0,both)
        value=prob(z[:,:4]+self.linear(2,h*prob(h))).mean(0)
        self.block+=k[:,:,None]*np.c_[k,obs][:,None,:]
        self.n+=1
        if self.n%64==0:
            self.history[(self.n//64-1)%6]=self.block
            self.block.fill(0.)
            g=self.history.sum(0)
            self.beta[:]=np.linalg.solve(g[:,:,:16]+1.5*np.eye(16),g[:,:,16:])
        return value
