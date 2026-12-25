"""Condition the forecast on likely beat lengths and their last three one, two, four and eight beat returns."""
from orbit_net import Orbit,torch,nn,F,BARS,PAST,STEP,SHIFTS
import numpy as np

def tables():
    beat=np.arange(14.,42.01,.25)
    spans=np.array([.5,1.,1.5,2.,3.,4.,5.,6.,7.,8.,10.,12.,14.,16.])
    check=np.rint(beat[:,None]*spans).astype('i8').clip(max=BARS)
    # for every lead respect the newest tap among all eight predictions in this issue
    gap=beat*np.array([1,2,4,8])[:,None]
    horizon=np.array(SHIFTS)[:,None,None,None]
    n=np.ceil((horizon+STEP-1)/gap[:,None,:])+np.arange(3)[:,None]
    lag=np.rint(n*gap[:,None,:]).astype('i8')
    back=(lag-horizon).reshape(5,12,-1)
    assert back.min()>=STEP-1
    return check,back,(beat/40.).astype('f')

class Dance(Orbit):
    def __init__(self,i):
        super().__init__()
        self.grid=i!=0
        self.register_buffer('experiment',torch.tensor([i]))
        self.pulse=nn.Sequential(nn.Linear(58,32),nn.SiLU(),nn.Linear(32,2))
        self.adjust=nn.Sequential(nn.Linear(44,56),nn.SiLU(),nn.Linear(56,24),nn.SiLU(),nn.Linear(24,1))
        nn.init.zeros_(self.adjust[-1].weight)
        nn.init.zeros_(self.adjust[-1].bias)
        check,back,beat=tables()
        pos=PAST-back[:,:,None,:]+np.arange(STEP)[:,None]
        assert pos.max()==PAST
        for k,v in [('check',check),('pos',pos.clip(min=0)),('duration',beat)]:
            self.register_buffer(k,torch.as_tensor(v),persistent=False)
        self.register_buffer('part',torch.eye(4)[None,:,None,None,:],persistent=False)
        self.register_buffer('lead',torch.tensor([.02,.125,.25,.5,1.])[None,None,:,None],persistent=False)
    def correlations(self,x):
        self.state=super().correlations(x)
        return self.state
    def votes(self,x,feat,age):
        u=feat[...,[5,6,10,11]]
        padded=F.pad(u,(0,0,0,1))
        positions=padded[:,:,self.check].flatten(3)
        p=self.duration[None,None,:,None].expand(len(x),4,-1,1)
        params=torch.cat((positions,p,age.expand_as(p)),-1)
        strength=self.pulse(params)
        # the first tempo distribution is shared, the second can follow an independent subdivision
        a=strength[...,0].mean(1,keepdim=True).expand(-1,4,-1)
        probs=(torch.stack((a,strength[...,1]),-1)*3.).softmax(-2)
        confidence=probs.square().sum(-2)
        frames=F.pad(x,(1,0))[:,:,self.pos]
        evidence=(frames.flatten(2,4)@probs).reshape(len(x),4,5,12,STEP,2).transpose(3,4).flatten(-2)
        if not self.grid:return evidence*0.,confidence*0.
        return evidence,confidence
    def forward(self,x):
        raw=super().forward(x).permute(0,3,2,1)
        feat=self.state
        del self.state
        heard=(x.amax(1)>0.).sum(-1)[:,None,None,None]
        age=heard/960.
        votes,conf=self.votes(x,feat,age)
        prob=raw.sigmoid()
        common=prob.mean(1,keepdim=True).expand_as(prob)
        state=torch.stack((raw.clamp(-8.,8.)*.25,prob,common,age.expand_as(prob),self.lead.expand_as(prob),self.lead.sqrt().expand_as(prob)),-1)
        other=(feat[:,:,0,None,None,19:23],self.part,conf[:,:,None,None,:],prob.permute(0,2,3,1)[:,None])
        src=torch.cat((votes,state,*[v.expand(*prob.shape,-1) for v in other]),-1)
        adjust=self.adjust(src).squeeze(-1)
        res=raw+6.*torch.tanh(adjust/6.)*(heard>48)
        return res.permute(0,3,2,1)
