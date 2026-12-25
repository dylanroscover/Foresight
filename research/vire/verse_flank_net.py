"""Use the shape around a past strike to infer a new attack time from completed history."""
from orbit_net import Orbit,BARS,STEP,SHIFTS,PAST,torch,nn,F
from verse_polish_net import Extract,Readout,LAG,np

class Source(Extract):
    def __init__(self):
        super().__init__()
        self.revise=Readout(1)
    def forward(self,x):
        immediate,hidden=super().forward(x)
        m=hidden.unfold(1,LAG+1,1).transpose(2,3).flatten(2)
        delayed=self.revise(m).sigmoid()
        return torch.cat((immediate,F.pad(delayed,(0,0,0,LAG))),-1)

def history(a):
    # the last four frames have not yet received their delayed estimates
    mature=torch.cat((a[:,:-LAG,4:],a[:,:-LAG,3:4]),-1)
    return torch.cat((mature,a[:,-LAG:,:4]),1).transpose(1,2).contiguous()

class Flank(nn.Module):
    def __init__(self,index):
        super().__init__()
        self.index=index
        self.register_buffer('kind',torch.tensor([index]))
        self.match=nn.Sequential(nn.Linear(32,24),nn.SiLU(),nn.Linear(24,5))
        self.fit=nn.Sequential(nn.Linear(64,64),nn.SiLU(),nn.Linear(64,32),nn.SiLU(),nn.Linear(32,1))
        nn.init.zeros_(self.fit[-1].weight)
        nn.init.zeros_(self.fit[-1].bias)
        span=torch.arange(-5,STEP+5)
        lead=torch.tensor(SHIFTS)
        lag=torch.arange(BARS)
        # past-only taps outside the available buffer become zero
        pos=PAST-1+lead[:,None,None]+span[:,None]-lag
        assert pos.min()>=0 and pos.max()<PAST+BARS
        self.register_buffer('pos',pos.clamp_max(PAST),persistent=False)
        self.register_buffer('allowed',lag>=lead[:,None]+STEP-1,persistent=False)

    def profiles(self,x,feat,logits):
        fixed=logits[:,:3,:,:10].transpose(-1,-2).reshape(len(x),3,5,2,BARS)
        learned=self.match(feat[:,:3]).transpose(-1,-2).unsqueeze(-2)
        weights=(torch.cat((fixed,learned),3)*3.).masked_fill(~self.allowed[:,None,:],-1.e4).softmax(-1)
        past=F.pad(x[:,:3],(0,1))[:,:,self.pos]
        returns=weights@past.transpose(-1,-2)
        return returns.unfold(-1,11,1).transpose(3,4)
    def forward(self,x,feat,logits,context,prior):
        p=self.profiles(x,feat,logits)
        centers=p[:,:,:,:,2,5].permute(0,2,3,1)
        if self.index==0:p=p[...,5:6].expand_as(p)
        shared=torch.cat((centers,prior.sigmoid().permute(0,2,3,1)),-1)
        z=torch.cat((context[:,:3],p.flatten(-2),shared[:,None].expand(-1,3,-1,-1,-1)),-1)
        delta=6.*torch.tanh(self.fit(z).squeeze(-1)/6.)
        return prior[:,:3]+delta

def record(net):
    def save(module,args,v):
        net.parts=args[0],v
    def store(module,args,v):
        net.summary=args[0],v[...,0]
    net.probe.register_forward_hook(save)
    net.head.register_forward_hook(store)
    return net
def adjusted(net,flank,x):
    out=net(x)
    return flank(x,*net.parts,*net.summary).permute(0,3,2,1),out
