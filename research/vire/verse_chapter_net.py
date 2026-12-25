"""Compare frozen forecasts with two independently retrieved continuations from this stream."""
from verse_verdict_net import torch,nn,np,F,Verdict,SHIFTS,cost
# Center c is the newest available detection at refresh j, four hops behind j.
# Cover the last 320 ms densely and a further 4.8 seconds sparsely.
TAPS=np.r_[np.arange(16),np.arange(20,256,5)]
assert len(TAPS)==64 and TAPS[-1]==255
LIMIT=9000
def correct(p,adjustment):
    gain=torch.exp(adjustment)
    return p*gain/(1.+p*(gain-1.))

@torch.no_grad()
def search(q,c,start):
    # q is the completed detector, rounded to 1/8. Keys use integer arithmetic in fp32.
    # Search chronologically so an exact tie always chooses the earliest matching passage.
    low=torch.clamp(c.min()-LIMIT,min=255)
    high=c.max()-240
    if high<low:return c.new_zeros((len(c),2))
    taps=torch.as_tensor(TAPS,device=q.device)
    pool=torch.arange(low,high+1,device=q.device)
    a=q[(c[:,None]-taps).clamp_min(0)].float().flatten(1)
    b=q[pool[:,None]-taps].float().flatten(1)
    n=a.square().sum(1)[:,None]
    m=b.square().sum(1)[None]
    h=c[:,None]-pool
    valid=(pool>=start[:,None]+255)&(m>=64)&(n>=64)&(h>=240)&(h<=LIMIT)
    score=(2.*(a@b.T))/(n+m).clamp_min(1.)
    # Invalid rows are never used, even as predictors of silence.
    out=[]
    for select in [h<=960,h>960]:
        best,idx=score.masked_fill(~(valid&select),-1.).max(1)
        out.append(torch.where(best>0,c-pool[idx],0))
    return torch.stack(out,1)

@torch.no_grad()
def library(d,starts,n):
    # Only materialize distances at actual issue refreshes. Each recording is isolated.
    q=(8.*d).round()
    prior=torch.zeros((len(q),2),device=d.device,dtype=torch.int32)
    for first,length in zip(starts.cpu().tolist(),n.cpu().tolist()):
        if length<=496:continue
        for j in torch.arange(496,length,8,device=d.device).split(512):
            c=j-4
            prior[first+j]=search(q[first:first+length],c,torch.zeros_like(c)).int()
    return prior

class Chapter(Verdict):
    def __init__(self,i):
        super().__init__(1)
        self.mode=i
        self.register_buffer('chapter',torch.tensor([i]))
        self.gate.fill_(1.)
        self.proj=nn.Sequential(nn.Linear(82,64),nn.SiLU(),nn.Linear(64,32),nn.SiLU(),nn.Linear(32,2))
        nn.init.zeros_(self.proj[-1].weight)
        nn.init.zeros_(self.proj[-1].bias)

    def features(self,p,d,j,start,table=None):
        core=super().features(p,d,j,start)
        core[...,5:8]=0.
        c=j-4
        if table is None:
            delta=search((8.*d).round(),c,start)
        else:
            delta=table[j].long()
        usable=delta>0
        if self.mode==0:
            usable=usable.clone()
            usable[:,1]=False
        taps=torch.as_tensor(TAPS,device=d.device)
        ref=c[:,None]-delta
        valid=usable[:,:,None]
        def take(pos,mask):
            x=d[torch.where(mask,pos,0)]
            return (8.*x).round()*.125*mask[...,None]
        a=take(c[:,None,None]-taps,valid)
        b=take(ref[:,:,None]-taps,valid)
        cross=2.*a*b
        amp=a*a+b*b
        sim=cross.sum((2,3))/amp.sum((2,3)).clamp_min(.125)
        local=cross[:,:,:16].sum((2,3))/amp[:,:,:16].sum((2,3)).clamp_min(.125)
        lane=cross.sum(2)/amp.sum(2).clamp_min(.125)
        act=(a.sum(2)+b.sum(2))*.0625
        age=(delta.float()/LIMIT)*usable
        context=torch.stack((sim[...,None].expand_as(lane),local[...,None].expand_as(lane),lane,act,age[...,None].expand_as(lane)),-1)
        # Max target is j-240+209+7+2+9 = j-13, always inside the observed prefix.
        shift=j.new_tensor([0,9 if self.mode==2 else 0])
        history=j[:,None]-delta+shift
        pos=history[:,:,None,None]+torch.as_tensor(SHIFTS,device=d.device)[:,None]+torch.arange(-2,10,device=d.device)
        rows=take(pos,valid[...,None]).transpose(2,3)
        env=rows.unfold(2,5,1)
        derived=torch.cat((env,env[...,2].unsqueeze(4).expand(-1,-1,-1,-1,4,-1),
                      context[:,:,None,None].expand(-1,-1,8,5,-1,-1)),-1)
        return torch.cat((core,derived.permute(0,2,3,4,1,5).flatten(-2)),-1)
    def scores(self,x):
        # Train the change attributable to memory. With no eligible passage the change is exactly zero.
        base=torch.cat((x[...,:54],torch.zeros_like(x[...,54:])),dim=-1)
        a=self.proj(x)
        null=self.proj(base)
        return 4.*torch.tanh((a[...,0]-null[...,0])*.25),a[...,1]
    def forward(self,x):return self.scores(x)[0]

def training_loss(aux,y,j,centers):
    # Learn if this instrument plays anywhere in the 420 ms neighborhood of each target.
    ix=j[:,None,None,None]+centers[None,:,:,None]+torch.arange(-10,11,device=y.device)
    active=y[ix].amax(-2).transpose(1,2).float()
    return F.binary_cross_entropy_with_logits(aux,active)

@torch.no_grad()
def anchored(key,raw,d,starts,n):
    # Do not read across a song boundary, even for short final groups. Training selects only complete groups.
    p=raw.sigmoid()
    counts=n.long()//8
    song=torch.repeat_interleave(torch.arange(len(n),device=p.device),counts)
    base=counts.cumsum(0)-counts
    first=starts[song]
    j=first+8*(torch.arange(len(song),device=p.device)-base[song])
    grid=torch.arange(8,device=p.device)
    result=raw.clone()
    assert (j+7<first+n[song]).all()
    for s in range(0,len(j),128):
        ix=j[s:s+128]
        f=key.features(p,d,ix,first[s:s+128])
        delta=key(f)
        t=ix[:,None]+grid
        result[t,:,:3]+=delta[...,:3]
    assert torch.equal(result[:,:,3],raw[:,:,3])
    assert torch.isfinite(result).all()
    return result

def load_key(file,device):
    from verse_keyecho_net import KeyEcho
    model=KeyEcho(2)
    with np.load(file) as f:
        state={k:torch.from_numpy(v) for k,v in f.items()}
    assert state['choice'].item()==1 and state['keyecho'].item()==2
    model.load_state_dict(state)
    return model.to(device).eval().requires_grad_(False)
