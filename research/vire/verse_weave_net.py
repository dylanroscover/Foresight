"""Learn an audio tempo distribution and read the same past beat positions across all instruments."""
from verse_flank_net import Source,history,record,torch,nn,F,np,PAST,SHIFTS,BARS,STEP
from verse_dance_net import Dance

def tables():
    period=np.arange(10.,50.01,.25)
    harmonic=np.array([.25,.5,.75,1.,1.5,2.,2.5,3.,4.,5.,6.,7.,8.,10.,12.,16.])
    fit=np.rint(period[:,None]*harmonic).astype('i8').clip(max=BARS)
    horizon=np.array(SHIFTS)[:,None,None]
    distance=(horizon+STEP-1)/period
    reads=[]
    for step,phase,width in [(1,0.,8),(4,0.,4),(1,.5,4)]:
        cycles=np.ceil((distance-phase)/step)+np.arange(width)[:,None]
        lag=np.rint((cycles*step+phase)*period).astype('i8')
        reads.append(lag)
    lag=np.concatenate(reads,1)
    assert (lag>=horizon+STEP-1).all()
    # all taps are at least as old as the issuing frame. pad any missing history on the left
    pos=PAST+horizon-lag
    return period.astype('f'),fit,pos

class Weave(nn.Module):
    def __init__(self,i):
        super().__init__()
        self.index=i
        self.register_buffer('kind',torch.tensor([i]))
        beat,fit,start=tables()
        pos=start[:,:,None,:]+np.arange(STEP)[:,None]
        assert pos.max()==PAST
        for name,a in [('beat',beat),('fit',fit),('pos',pos.clip(min=0))]:
            self.register_buffer(name,torch.from_numpy(a),persistent=False)
        self.pace=nn.Sequential(nn.Linear(66,48),nn.SiLU(),nn.Linear(48,24),nn.SiLU(),nn.Linear(24,1))
        self.adjust=nn.Sequential(nn.Linear(96,64),nn.SiLU(),nn.Linear(64,32),nn.SiLU(),nn.Linear(32,1))
        nn.init.zeros_(self.adjust[-1].weight)
        nn.init.zeros_(self.adjust[-1].bias)

    def distribution(self,x,f):
        g=torch.stack([f[:,0,:,1],f[:,0,:,6],f[:,0,:,11],f[:,:,:,10].amax(1)],-1)
        curve=F.pad(g,(0,0,0,1))[:,self.fit].flatten(2)
        age=(x.amax(1)>0.).float().mean(1,keepdim=True)
        period=self.beat[None].expand(len(x),-1)*.025
        z=torch.cat([curve,period[...,None],age.expand_as(period)[...,None]],2)
        logits=self.pace(z).squeeze(-1)*3.
        prob=logits.softmax(-1)
        info=torch.cat((age,(prob*period).sum(-1,True),prob.amax(-1,True),prob.square().sum(-1,True)),-1)
        return logits,prob,info

    def forward(self,x,f,context,prior):
        logits,p,info=self.distribution(x,f)
        v=F.pad(x,(1,0))[:,:,self.pos]
        votes=(v.reshape(len(x),-1,p.shape[-1])@p[:,:,None]).reshape(len(x),4,5,16,8)
        if self.index==2:
            # same capacity, replace the other three parts by copies of the current one
            rows=votes.transpose(3,4).repeat(1,1,1,1,4)
        else:
            rows=votes.permute(0,2,4,1,3).flatten(3)[:,None].expand(-1,4,-1,-1,-1)
        prior_p=prior.sigmoid().permute(0,2,3,1)[:,None].expand(-1,4,-1,-1,-1)
        extra=info[:,None,None,None,:].expand_as(prior_p)
        delta=self.adjust(torch.cat((context,rows,prior_p,extra),-1))[...,0]
        return prior+5.*torch.tanh(delta/5.),logits

def base_scores(base,x):
    bass=base(x).permute(0,3,2,1)[:,3:]
    return torch.cat((base.summary[1][:,:3],bass),1)

def teach(logits,grid,duration,pos):
    valid=(duration>=grid.min())&(duration<=grid.max())&(pos>=120)
    target=(-(grid[None]-duration[:,None]).square()/(2*.28**2)).softmax(1)
    cost=-(target*logits.log_softmax(1)).sum(1)
    return (cost*valid).sum()/valid.sum().clamp_min(1)
