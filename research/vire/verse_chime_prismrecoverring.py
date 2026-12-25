"""One-pass online calibration for the mixed detector. Never changes an issued call."""
import numpy as np
class Adjusted:
    def __init__(self):
        self.level=np.zeros((203,5,4),'f')
        self.history=np.zeros((5,4),'f')
        self.scheduled=np.zeros((235,4,4,3),'d')
        self.total=np.zeros((9,4,4),'d')
        self.steps=np.array([5,25,50,100,200])
        self.h=np.arange(4)
        self.j,self.g=np.triu_indices(5,1)
        self.delta=self.steps[self.g]-self.steps[self.j]
        self.taper=np.asarray([.85,.96,1.,.96,.85],'f')[None,:,None]
        self.shift=self.delta[:,None]-np.arange(-2,3)
        self.weights=(.63**(self.g-self.j-1)).astype('f')
    def step(self,t,p,mature,quiet,mute):
        self.history[t%5]=mature
        valid,x,y=self.scheduled[(t-34-self.steps[:4])%235,self.h].transpose(2,0,1)
        if valid.any():
            z=np.broadcast_to(self.history.max(0),x.shape).astype('d')
            self.total+=valid*np.stack([np.ones_like(x),x,y,z,x*x,y*y,x*y,x*z,y*z])
        self.level[t%203]=p
        a=t-1
        old=self.level[a%203]
        ok=(old>=.30)&(old>=self.level[(a-2)%203])&(old>self.level[(a-1)%203])&(old>=p)&(quiet<3)&(a>=2)
        if mute:ok[:,3]=False
        entry=self.scheduled[t%235]
        entry.fill(0.)
        output=ok&(old>=.56)
        output[2,3]=ok[2,3] and old[2,3]>=np.float32(.68)
        if ok[:4].any():
            patch=self.level[(a-self.shift)%203,self.g[:,None]]
            val=(patch*self.taper).max(1)
            w=self.weights*(a>=self.delta+2)
            support=np.zeros((4,4),'f');norm=np.zeros(4,'f')
            np.add.at(support,self.j,w[:,None]*val);np.add.at(norm,self.j,w)
            support/=norm[:,None].clip(1.e-6)
            new=ok[:4]&(norm[:,None]>0)
            entry[:,:,0]=new;entry[:,:,1]=old[:4];entry[:,:,2]=support
            n,sx,sy,sz,xx,yy,xy,xz,yz=self.total
            pop=n.clip(1);x=old[:4].astype('d');y=support.astype('d')
            xy=xy-sx*sy/pop
            yy=yy-sy*sy/pop
            yz=yz-sy*sz/pop
            b=xy/(.3+xx-sx*sx/pop)
            slope=(yz-b*(xz-sx*sz/pop))/(1.15+np.maximum(0.,yy-b*xy))
            change=slope.clip(-.5,.75)*(y-(sy+3*x)/(n+3)-b*(x-sx/pop))
            change[0,2]=(yz/(1.15+yy)*(y-sy/pop))[0,2]
            delta=np.where(new&(n>=4),change,0.).clip(-.16,.16).astype('f')
            output[:4]=ok[:4]&(old[:4]+delta>=.56)
            output[2,3]=ok[2,3] and old[2,3]>=np.float32(.68)
        return output
class Substep:
    def __init__(self):
        self.window=np.zeros((31,192),'f')
        self.stash=np.zeros((14,3),'f')
        self.reference=Adjusted()
        self.adjusted=Adjusted()
    def image(self,t,x):
        self.window[t%31]=x
        return np.ascontiguousarray(self.window[(t+1+np.arange(31))%31].reshape(31,48,4).transpose(1,0,2))
    def update(self,t,original,y):
        self.stash[t%14]=y.max(0)
        cue=original.copy()
        if t>=43:cue[:3]=.5*(cue[:3]+np.maximum(cue[:3],self.stash[(t-13)%14]))
        return cue
