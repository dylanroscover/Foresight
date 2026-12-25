"""Learn when a new forecast agrees with older estimates and recently heard onsets."""
from verse_staff_net import torch,nn,F,np,SHIFTS,STEP
from verse_payoff_net import penalty
LAGS=(128,512)

def offsets(shift):
    # the last available revised drum observation at the block start is four hops old
    lead=np.asarray(SHIFTS)
    step=np.arange(8)
    local=step[:,None]+np.arange(-4,4)
    old=step[:,None,None,None]+lead[None,:,None,None]-lead[None,None,:,None]+np.array([-2,0,2])-shift
    old=np.where(lead[:,None,None]<lead[None,:,None],old,999)
    assert old[old!=999].max()<0
    hist=np.arange(-515,-3)
    return np.where(local<=7,local,999),old,hist,hist[:,None]-lead[None,:]-shift

class Verdict(nn.Module):
    def __init__(self,i):
        super().__init__()
        assert i in (0,1,2)
        self.index=i
        self.register_buffer('choice',torch.tensor([i]))
        for name,a in zip(('local','old','obs','prev'),offsets(7 if i==2 else 0)):
            self.register_buffer(name,torch.as_tensor(a,dtype=torch.long),persistent=False)
        ids=np.indices((8,5,4))
        tag=np.concatenate([np.eye(s)[idx] for idx,s in zip(ids,(8,5,4))],-1)
        self.register_buffer('tag',torch.from_numpy(tag).float(),persistent=False)
        gate=torch.ones((8,5,4))
        gate[:,:2,3]=0
        self.register_buffer('gate',gate,persistent=False)
        self.proj=nn.Sequential(nn.Linear(54,32),nn.SiLU(),nn.Linear(32,16),nn.SiLU(),nn.Linear(16,1))
        nn.init.zeros_(self.proj[-1].weight)
        nn.init.zeros_(self.proj[-1].bias)

    def features(self,p,d,j,start):
        b=len(j)
        lane=torch.arange(5,device=j.device)
        def gather(a,lag,src=None):
            shape=(-1,)+(1,)*lag.ndim
            ix=j.view(*shape)+lag
            good=(ix>=start.view(*shape))&(lag!=999)
            idx=torch.where(good,ix,0)
            raw=a[idx] if src is None else a[idx,src]
            return raw*good.reshape(*good.shape,*([1]*(raw.ndim-good.ndim)))
        center=p[j[:,None]+torch.arange(8,device=j.device)]
        near=gather(p,self.local).permute(0,1,3,4,2)
        cross=center[:,:,:,None].expand(-1,-1,-1,4,-1)
        if self.index:
            old=gather(p,self.old,lane[:,None]).permute(0,1,2,5,3,4).reshape(b,8,5,4,15)
            sensed=gather(d,self.obs)[:,:,None,:].expand(-1,-1,5,-1)
            past=gather(p,self.prev,lane)
            stats=[]
            for n in LAGS:
                x,y=past[:,-n:],sensed[:,-n:]
                stats.extend([z.mean(1) for z in (x,y,x*y,x*x,y*y)])
            trust=torch.stack(stats,-1)[:,None].expand(-1,8,-1,-1,-1)*4.
        else:
            old=p.new_zeros((b,8,5,4,15))
            trust=p.new_zeros((b,8,5,4,10))
        return torch.cat((near,cross,self.tag[None].expand(b,-1,-1,-1,-1),old,trust),-1)

    def forward(self,feat):
        return self.gate*2.*torch.tanh(.5*self.proj(feat).squeeze(-1))

def cost(logit,label,part):
    # retain the fixed training profile and the same one-to-one expected matching objective
    profile=logit.new_tensor([.21,.70,1.,.70,.21])[:,None]
    truth=(label*profile).amax(-2).transpose(1,2)
    err=F.binary_cross_entropy_with_logits(logit,truth,reduction='none')
    loss=((err*(1.+3.3*truth)+.001*logit.square())*part).mean()
    adjacent=logit.reshape(-1,16,5,4)
    target=label.reshape(-1,2,5,8,5,4).transpose(1,2).reshape(-1,5,16,5,4)
    return loss+penalty(adjacent,target,1,part)
