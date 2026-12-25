"""Learn the amount of excess and missing hi-hat evidence at each of two observation ages."""
from verse_flank_net import Source,torch,nn,F,np
from verse_polish_net import painted
SPAN=12
WIDTH=135

def join(q,x):
    # the fourth-later update for t first exists at t+4
    heard=F.pad(q[:,:-4,4:7],(0,0,4,0))
    return torch.cat((q[:,:,:4],heard,(x[:,:,64:192].float()-72.)*.02),-1)

class Listen(Source):
    def forward(self,x):
        return join(super().forward(x),x).half()

def compose(base,raw,mode):
    if not mode:
        return (torch.logit(base.clamp(1.e-5,1.-1.e-5))+raw[...,0]).sigmoid()
    up,down=raw.sigmoid().unbind(-1)
    return base*(1.-down)+(1.-base)*up

def loss(base,raw,want,mode):
    wt=1.+want
    if not mode:
        logits=torch.logit(base.clamp(1.e-5,1.-1.e-5))+raw[...,0]
        return (wt*F.binary_cross_entropy_with_logits(logits,want,reduction='none')).mean()
    space=torch.stack([1.-base,base],-1)
    change=torch.stack([(want-base).relu(),(base-want).relu()],-1)
    # avoid dividing by probabilities at the extremes
    return ((space*F.softplus(raw)-change*raw).sum(-1)*wt).mean()

class Shift(nn.Module):
    def __init__(self,i):
        super().__init__()
        self.mode=i
        self.register_buffer('variant',torch.tensor([i]))
        self.enter=nn.Linear(WIDTH,32)
        self.read=nn.Sequential(nn.Linear(32*SPAN,64),nn.SiLU(),nn.Linear(64,4))
        nn.init.zeros_(self.read[-1].weight)
        nn.init.constant_(self.read[-1].bias,-2.5 if i else 0.)
    def project(self,window):
        if self.mode==2:window=F.pad(window[...,:7],(0,128))
        return F.silu(self.enter(window))
    def forward(self,window):
        feat=self.project(window).flatten(-2)
        return self.read(feat).unflatten(-1,(2,2))
    def adjust(self,q,x):
        features=join(q,x)
        base=features[:,:,[2,6]]
        frames=F.pad(self.project(features),(0,0,SPAN-1,0),value=0.)
        # training left-pads the observation, before the input projection
        pad=self.project(torch.zeros_like(features[:,:1]))
        frames[:,:SPAN-1]=pad
        scores=self.read(frames.unfold(1,SPAN,1).transpose(-1,-2).flatten(-2)).unflatten(-1,(2,2))
        result=compose(base,scores,self.mode)
        out=q.clone()
        out[:,:,2]=result[:,:,0]
        out[:,:-4,6]=result[:,4:,1]
        return out

def labels(y,n,starts,idx,rows):
    center=idx[:,None]-torch.tensor([3,7],device=y.device)
    pos=center[...,None]+torch.arange(-2,3,device=y.device)
    offset=pos-starts[rows,None,None]
    ok=(offset>=0)&(offset<n[rows,None,None])&(center>=starts[rows,None])[...,None]
    value=y[torch.where(ok,pos,0),2].float()*ok
    return (value*y.new_tensor([.10,.55,1.,.55,.10])).sum(-1).clamp_max(1.)
