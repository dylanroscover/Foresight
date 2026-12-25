"""Condition the recurrent estimates on four previous rhythmic patterns around the due time."""
from verse_sequence_net import base_scores,record,Source,Sequence,history,Dance,np,nn,torch,F,PAST,SHIFTS,STEP
from verse_weave_net import Weave

def tables():
    beat=np.arange(10.,50.01,.25)
    span=np.array([.25,.5,.75,1.,1.5,2.,2.5,3.,4.,5.,6.,7.,8.,10.,12.,16.])
    index=np.rint(beat[:,None]*span).astype('i8').clip(max=640)
    shift=np.array(SHIFTS)[:,None,None]
    minimum=(shift+STEP-1)/beat
    first=np.ceil(minimum)+np.arange(4)[:,None]
    # a cycle and its two neighboring sixteenths on either side must all fit in the observed prefix
    whole=4*(np.ceil((minimum+.5)/4.)+np.arange(4)[:,None])
    phases=(whole[:,:,None]+np.arange(-2,3)[:,None]*.25).reshape(5,20,-1)
    lag=np.rint(np.concatenate((first,phases),1)*beat).astype('i8')
    start=PAST+shift-lag
    assert start.max()+7==PAST
    return index,start

def frozen(path):
    with np.load(path) as w:
        seq=Sequence(1)
        seq.load_state_dict({k[9:]:torch.from_numpy(v) for k,v in w.items() if k.startswith('sequence.')})
        tempo=Weave(1).pace
        tempo.load_state_dict({k[5:]:torch.from_numpy(v) for k,v in w.items() if k.startswith('pace.')})
    return seq.requires_grad_(False).eval(),tempo.requires_grad_(False).eval()

class Subdiv(nn.Module):
    def __init__(self,i):
        super().__init__()
        self.index=i
        self.register_buffer('kind',torch.tensor([i]))
        fit,begin=tables()
        self.register_buffer('fit',torch.from_numpy(fit),persistent=False)
        pos=(begin[:,:,None,:]+np.arange(STEP)[:,None]).clip(min=0)
        self.register_buffer('pos',torch.from_numpy(pos),persistent=False)
        self.register_buffer('beat',torch.arange(10.,50.01,.25)*.025,persistent=False)
        self.adjust=nn.Sequential(nn.Linear(92,64),nn.SiLU(),nn.Linear(64,32),nn.SiLU(),nn.Linear(32,1))
        nn.init.zeros_(self.adjust[-1].weight)
        nn.init.zeros_(self.adjust[-1].bias)
    def votes(self,x,f,tempo):
        age=(x.amax(1)>0.).float().mean(1,keepdim=True)
        g=torch.stack([f[:,0,:,1],f[:,0,:,6],f[:,0,:,11],f[:,:,:,10].amax(1)],-1)
        curve=F.pad(g,(0,0,0,1))[:,self.fit].flatten(2)
        period=self.beat[None].expand(len(x),-1)
        z=torch.cat([curve,period[...,None],age.expand_as(period)[...,None]],-1)
        p=(tempo(z).squeeze(-1)*7.).softmax(1)
        info=torch.cat([age,(p*period).sum(1,True),p.amax(1,True),p.square().sum(1,True)],-1)
        r=F.pad(x,(1,0))[:,:,self.pos]
        votes=(r.reshape(len(x),-1,161)@p[:,:,None]).reshape(len(x),4,5,24,8).transpose(3,4)
        if not self.index:return votes*0.,info*0.
        if self.index==2:
            core=votes[...,6::5].repeat_interleave(5,-1)
            votes=torch.cat([votes[...,:4],core],-1)
        return votes,info

    def forward(self,x,f,ctx,prior,seq,tempo):
        v,info=self.votes(x,f,tempo)
        anchor=torch.cat((v[...,:4],v[...,6::5]),-1).permute(0,2,3,1,4).flatten(-2)
        scores=torch.cat([u.sigmoid().permute(0,2,3,1) for u in (prior,seq)],-1)
        more=torch.cat([anchor,scores,info[:,None,None].expand(-1,5,8,-1)],-1)
        change=self.adjust(torch.cat((ctx,v,more[:,None].expand(-1,4,-1,-1,-1)),-1))[...,0]
        out=seq+5.*torch.tanh(change/5.)
        low=torch.cat([prior[:,3:,:2],out[:,3:,2:]],2)
        return torch.cat([out[:,:3],low],1)
