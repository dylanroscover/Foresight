"""Four-instrument detector with a regularized within-performance memory.
A spectral patch ending at t describes an attack at t-14. All stacks are streaming."""
from torch import nn
import torch,numpy as np
from torch.nn import functional as F
steps=(1,2,4,4,2,1)
span=31
delay=11
width=48
period=64
depth=6
def prepare(images):
    # Exclude previous detector channels from the spectral estimator. Feed those priors separately.
    x=images.float().clone()
    x[...,157:160]=64.
    x[...,189:192]=64.
    return x
def absorb(z,mode,ablate=0):
    # Local and learned statistics. Context can see only earlier completed blocks.
    raw=z[...,:4]
    b,n=raw.shape[:2]
    if not mode or ablate==1:return torch.zeros_like(z[...,:8])
    k=F.normalize(z[...,8:24],dim=-1,eps=1.e-5)
    val=torch.cat([raw.sigmoid(),torch.tanh(z[...,24:28])],-1)
    pad=(-n)%period
    key=F.pad(k,(0,0,0,pad)).reshape(b,-1,period,16)
    obs=F.pad(val,(0,0,0,pad)).reshape(b,-1,period,8)
    if ablate==2:obs=F.pad(obs[:,:,:-11],(0,0,11,0))
    stat=key.transpose(2,3)@torch.cat([key,obs],3)
    # Exclusive rolling context. Check against a direct streaming implementation.
    roll=F.pad(stat.cumsum(1),(0,0,0,0,1,0))[:,:-1]
    mat=roll-F.pad(roll,(0,0,0,0,depth,0))[:,:len(roll[0])]
    lhs=mat[...,:16]+torch.eye(16,device=z.device)*1.5
    rhs=mat[...,16:]
    weights=torch.linalg.solve_ex(lhs,rhs).result
    return (key@weights).reshape(b,-1,8)[:,:n]
class Split(nn.Module):
    def __init__(self,mode):
        self.mode=mode
        super().__init__()
        self.first=nn.Linear(384,width)
        self.block=nn.ModuleList(nn.Linear(3*width,width) for _ in steps)
        self.last=nn.Linear(width,48)
        self.combine=nn.Sequential(nn.Linear(24,32),nn.SiLU(),nn.Linear(32,4))
    def encode(self,x):
        a=torch.cat([(x[:,2:]-72.)/50.,(x[:,2:]-x[:,:-2])/28.],2)
        x=F.silu(self.first(a))
        for d,m in zip(steps,self.block):
            # Causal three taps with a residual centered two dilations back.
            y=m(torch.cat([x[:,:-2*d],x[:,d:-d],x[:,2*d:]],2))
            x=x[:,d:-d]+.65*F.silu(y)
        return self.last(x)
    def forward(self,image,ablate=0):
        z=self.encode(prepare(image))
        memory=absorb(z,self.mode,ablate)
        # Three aligned raw detector scores enter late. Fourth instrument has no prior here.
        a=(image[:,span-8:-7,157:160].float()-64.)/128.
        pri=F.pad(a,(0,1)) if ablate!=3 else torch.zeros_like(z[...,:4])
        ctx=torch.cat([z[...,:8].sigmoid(),torch.tanh(z[...,24:28]),pri,memory],-1)
        return z[...,:4]+self.combine(ctx),z
def objective(net,images,targets,masks,dry):
    pred,z=net(images)
    # Training labels are frozen annotation counts. All four outputs on all available rows.
    target=targets[...,1].float()/255.
    broad=(targets[...,0]>0).float()
    def bce(x,y):return (F.binary_cross_entropy_with_logits(x,y,reduction='none')*masks).mean()
    loss=bce(pred,target)+.45*bce(z[...,:4],target)+.18*bce(z[...,4:8],broad)
    if net.mode==2:
        # Reconstruct isolated kit onset contrast at two time scales, even through a backing.
        # A no-kit view receives a zero target. No dry image enters the inference computation.
        t=span-1-14
        y=dry[...,:128].float().unflatten(-1,(8,16)).mean(-1)
        m=y[:,t+1:-13]
        contrast=torch.cat([m-y[:,t-1:-15],m-y[:,t-5:-19]],-1).clip(-72.,96.)/40.
        fit=F.smooth_l1_loss(z[:len(y),:,32:],contrast,reduction='none',beta=.3)
        w=1.+2.*target[:len(y),:,:3].amax(-1,keepdim=True)
        loss=loss+.18*(w*fit).mean()
        # Rank a positive patch above a neighboring same-lane rest on the same performance.
        margin=F.softplus(2.+pred[:,:-6]-pred[:,6:])*target[:,6:]*(1.-broad[:,:-6])
        margin+=F.softplus(2.+pred[:,6:]-pred[:,:-6])*target[:,:-6]*(1.-broad[:,6:])
        loss=loss+.35*(margin*masks).mean()
    return loss
def test():
    torch.manual_seed(114);torch.set_num_threads(1)
    for mode in range(3):
        net=Split(mode)
        x=torch.randint(0,195,(3,785,192),dtype=torch.uint8)
        v,u=net(x)
        assert v.shape==(3,755,4)
        y=torch.randint(0,256,(3,755,4,3))
        for n in [1,63,64,65,128,384,385,613]:
            torch.testing.assert_close(net(x[:,:n+30])[0],v[:,:n],rtol=1.e-6,atol=5.e-6)
        loss=objective(net,x,y,torch.ones(3,1,4),x[:1])
        loss.backward()
        assert all(q.grad is not None and torch.isfinite(q.grad).all() for q in net.parameters())
    print('CAUSAL PATCHES VERIFIED',sum(q.numel() for q in net.parameters()))
if __name__=='__main__':test()
